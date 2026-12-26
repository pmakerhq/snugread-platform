require "rails_helper"

# == Schema Information
#
# Table name: libraries
#
#  id              :integer          not null, primary key
#  kind            :string           not null
#  last_scanned_at :datetime
#  name            :string           not null
#  path            :string           not null
#  setup_step      :string
#  slug            :string           not null
#  writable        :boolean          default(FALSE), not null
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#
# Indexes
#
#  index_libraries_on_path  (path) UNIQUE
#  index_libraries_on_slug  (slug) UNIQUE
#
RSpec.describe Library, :library_roots do
  def external(name: "Comics", path: external_root.join("comics"), **attrs)
    Pathname(path).mkpath
    described_class.new(name: name, kind: :external, path: path.to_s, **attrs)
  end

  it { is_expected.to validate_presence_of(:name) }

  it "rejects an unknown kind" do
    expect(described_class.new(name: "X", kind: "bogus")).not_to be_valid
  end

  describe "managed" do
    it "gets a path under the library root, a directory and is always writable" do
      library = described_class.create!(name: "Novels", kind: :managed)
      expect(library.path).to eq(library_root.join("novels").to_s)
      expect(File.directory?(library.path)).to be(true)
      expect(library).to be_writable
    end

    it "suffixes the slug on clash" do
      described_class.create!(name: "Novels", kind: :managed)
      expect(described_class.create!(name: "novels!", kind: :managed).slug).to eq("novels-2")
    end

    it "rejects a duplicate name regardless of case" do
      described_class.create!(name: "Novels", kind: :managed)
      expect(described_class.new(name: "NOVELS", kind: :managed)).not_to be_valid
    end

    it "is not saved when the folder cannot be created" do
      library_root.mkpath
      FileUtils.chmod(0o500, library_root)
      library = described_class.new(name: "Novels", kind: :managed)
      expect(library.save).to be(false)
      expect(library.errors.added?(:path, :not_creatable)).to be(true)
    end

    it "never escapes the library root through the name" do
      library = described_class.create!(name: "../../etc", kind: :managed)
      expect(library.path).to start_with(library_root.to_s)
    end
  end

  describe "external" do
    it "is read-only by default and stores the real path" do
      library = external.tap(&:save!)
      expect(library.path).to eq(external_root.join("comics").realpath.to_s)
      expect(library).not_to be_writable
    end

    it "normalizes .. and a trailing slash" do
      path = external_root.join("comics")
      path.mkpath
      library = described_class.create!(name: "C", kind: :external, path: "#{external_root}/other/../comics/")
      expect(library.path).to eq(path.to_s)
    end

    it "rejects a path outside the allowed roots" do
      outside = roots_dir.join("elsewhere").tap(&:mkpath)
      expect(external(path: outside)).not_to be_valid
    end

    it "rejects a sibling sharing the root prefix" do
      allow(described_class).to receive(:external_roots).and_return([ roots_dir.join("book") ])
      expect(external).not_to be_valid
    end

    it "rejects a symlink escaping the allowed root" do
      outside = roots_dir.join("secret").tap(&:mkpath)
      link = external_root.join("link")
      FileUtils.ln_s(outside, link)
      library = described_class.new(name: "L", kind: :external, path: link.to_s)
      expect(library).not_to be_valid
      expect(library.errors.added?(:path, :outside_roots)).to be(true)
    end

    it "rejects relative, missing and non-directory paths" do
      expect(described_class.new(name: "A", kind: :external, path: "books")).not_to be_valid
      missing = described_class.new(name: "B", kind: :external, path: external_root.join("nope").to_s)
      expect(missing).not_to be_valid
      expect(missing.errors.added?(:path, :not_found)).to be(true)
      file = external_root.join("file.txt").tap { |f| f.write("x") }
      expect(described_class.new(name: "C", kind: :external, path: file.to_s).tap(&:valid?).errors.added?(:path, :not_directory)).to be(true)
    end

    it "rejects an unreadable folder" do
      library = external
      FileUtils.chmod(0o000, library.path)
      expect(library.tap(&:valid?).errors.added?(:path, :not_readable)).to be(true)
    end

    it "only enables writing on a writable folder" do
      library = external(writable: true)
      FileUtils.chmod(0o555, library.path)
      expect(library.tap(&:valid?).errors.added?(:writable, :not_writable)).to be(true)
      FileUtils.chmod(0o755, library.path)
      expect(library).to be_valid
      expect(library.tap(&:save!)).to be_writable
    end

    it "does not recheck writability when only the name changes" do
      library = external.tap(&:save!)
      FileUtils.chmod(0o555, library.path)
      expect(library.update(name: "Renamed")).to be(true)
    end
  end

  describe "protected and overlapping paths" do
    %w[backups images cache].each do |name|
      it "rejects a folder inside the #{name} root" do
        protected = roots_dir.join(name)
        allow(described_class).to receive(:external_roots).and_return([ roots_dir ])
        expect(external(path: protected.join("books"))).not_to be_valid
        expect(external(path: protected).tap(&:valid?).errors.added?(:path, :protected)).to be(true)
      end
    end

    it "rejects a folder containing a protected root" do
      allow(described_class).to receive(:external_roots).and_return([ roots_dir ])
      expect(external(path: roots_dir.join("images/..")).tap(&:valid?).errors.added?(:path, :protected)).to be(true)
    end

    it "rejects nested libraries in both directions" do
      external(name: "Parent", path: external_root.join("a")).save!
      expect(external(name: "Child", path: external_root.join("a/b")).tap(&:valid?).errors.added?(:path, :overlaps)).to be(true)
      expect(external(name: "Same", path: external_root.join("a")).tap(&:valid?).errors.added?(:path, :overlaps)).to be(true)
      external(name: "Deep", path: external_root.join("c/d")).save!
      expect(external(name: "Up", path: external_root.join("c")).tap(&:valid?).errors.added?(:path, :overlaps)).to be(true)
    end

    it "rejects an external library containing the managed root" do
      described_class.create!(name: "Novels", kind: :managed)
      allow(described_class).to receive(:external_roots).and_return([ roots_dir ])
      expect(external(name: "All", path: roots_dir).tap(&:valid?).errors.added?(:path, :overlaps)).to be(true)
    end
  end

  describe "immutability" do
    it "refuses to change slug, kind or path" do
      library = described_class.create!(name: "Novels", kind: :managed)
      expect { library.slug = "x" }.to raise_error(ActiveRecord::ReadonlyAttributeError)
      expect { library.kind = "external" }.to raise_error(ActiveRecord::ReadonlyAttributeError)
      expect { library.path = "/tmp" }.to raise_error(ActiveRecord::ReadonlyAttributeError)
    end

    it "keeps the slug when the name changes" do
      library = described_class.create!(name: "Novels", kind: :managed)
      library.update!(name: "Fiction")
      expect(library.slug).to eq("novels")
    end
  end

  describe "renaming the folder" do
    let(:library) { described_class.create!(name: "Novels", kind: :managed) }

    def backup_of(original_path)
      FileBackup.create!(original_path:, backup_path: FileBackups.root.join("book.epub").to_s, checksum: "0" * 64, file_size: 4, reason: "removed")
    end

    it "follows the name of a managed library only" do
      library
      comics = external.tap(&:save!)
      expect { library.update!(name: "Fiction") }.to have_enqueued_job(LibraryFolderJob).with(library)
      expect { comics.update!(name: "Manga") }.not_to have_enqueued_job(LibraryFolderJob)
      expect { comics.rename_folder! }.not_to change { comics.reload.path }
    end

    it "moves the files, the address and the origin of the backups" do
      book = create(:book, library:, relative_path: "a/book.epub")
      FileUtils.mkdir_p(File.dirname(book.absolute_path))
      File.write(book.absolute_path, "text")
      backup = backup_of(book.absolute_path)
      other = backup_of("#{library.path}-2/a/book.epub")

      library.update!(name: "Fiction")
      LibraryFolderJob.perform_now(library)

      expect(library.reload).to have_attributes(slug: "fiction", path: library_root.join("fiction").to_s)
      expect(library_root.join("novels")).not_to exist
      expect(File.read(Book.find(book.id).absolute_path)).to eq("text")
      expect(backup.reload.original_path).to eq(library_root.join("fiction/a/book.epub").to_s)
      expect(other.reload.original_path).to eq("#{library_root}/novels-2/a/book.epub")
    end

    it "never takes a folder that exists, nor changes one that already fits" do
      library_root.join("fiction").mkpath
      library.update!(name: "Fiction")
      library.rename_folder!
      expect(library.reload.slug).to eq("fiction-2")
      expect { library.rename_folder! }.not_to change { library.reload.path }
    end

    it "changes nothing when the folder cannot be renamed" do
      library.update!(name: "Fiction")
      allow(File).to receive(:rename).and_raise(Errno::EACCES)
      expect { library.rename_folder! }.to raise_error(Errno::EACCES)
      expect(library.reload.slug).to eq("novels")
    end
  end

  it "leaves files in place on destroy" do
    library = described_class.create!(name: "Novels", kind: :managed)
    FileUtils.touch(File.join(library.path, "book.epub"))
    library.destroy
    expect(File.exist?(File.join(library.path, "book.epub"))).to be(true)
  end
end
