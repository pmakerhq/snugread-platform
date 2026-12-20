require "rails_helper"

RSpec.describe Trash, :backup_root, :library_roots do
  include ActiveJob::TestHelper

  let(:admin) { create(:user, :admin) }
  let(:library) { create(:library, name: "Managed") }
  let!(:emma) { add_book(title: "Emma") }

  def add_book(title:, library: self.library, path: nil)
    path ||= "Austen/#{title}.epub"
    full = Pathname(library.path).join(path)
    full.dirname.mkpath
    full.write("content of #{title}")
    create(:book, library: library, relative_path: path, title: title, sort_title: title.downcase, status: "ready")
  end

  describe ".move!" do
    it "stashes the file and soft-removes the book, keeping its reading data" do
      progress = create(:reading_progress, book: emma, user: admin)
      path = emma.absolute_path

      backup = described_class.move!(emma, by: admin)

      expect(File.exist?(path)).to be false
      expect(File.read(backup.backup_path)).to eq("content of Emma")
      expect(backup).to have_attributes(reason: "removed", book_id: emma.id, original_path: path)
      expect(backup.details).to include("title" => "Emma", "removed_by_id" => admin.id)
      expect(emma.reload).to have_attributes(status: "missing", removed_at: be_present)
      expect(ReadingProgress.exists?(progress.id)).to be true
      expect(described_class.entries).to eq([ backup ])
    end

    it "refuses a read-only library and leaves the file" do
      external = create(:library, kind: :external, path: external_root.join("ro").tap(&:mkpath).to_s)
      walden = add_book(title: "Walden", library: external)

      expect { described_class.move!(walden) }.to raise_error(Trash::Refused, /read-only/)
      expect(File.file?(walden.absolute_path)).to be true
      expect(walden.reload.removed_at).to be_nil
    end

    it "destroys a missing book: there is no file to keep" do
      File.delete(emma.absolute_path)
      emma.update!(status: "missing")

      described_class.move!(emma)

      expect(Book.exists?(emma.id)).to be false
      expect(FileBackup.count).to eq(0)
    end

    it "does nothing for a book already in the trash" do
      described_class.move!(emma)

      expect { described_class.move!(emma.reload) }.not_to change(FileBackup, :count)
      expect(Book.exists?(emma.id)).to be true
    end
  end

  describe ".restore!" do
    it "puts the file back at its original path and revives the book" do
      progress = create(:reading_progress, book: emma, user: admin)
      path = emma.absolute_path
      backup = described_class.move!(emma)

      expect { described_class.restore!(backup) }.to have_enqueued_job(BookAnalysisJob).with(emma)

      expect(File.read(path)).to eq("content of Emma")
      expect(emma.reload).to have_attributes(status: "pending", removed_at: nil, relative_path: "Austen/Emma.epub")
      expect(backup.reload.restored_at).to be_present
      expect(File.exist?(backup.backup_path)).to be false
      expect(emma.reading_progresses).to eq([ progress ])
      expect(described_class.entries).to be_empty
    end

    it "uses a suffixed layout path when the original is taken" do
      backup = described_class.move!(emma)
      File.write(emma.absolute_path, "another file")
      wanted = BookLayout.relative_path(**emma.layout_attributes)
      Pathname(library.path).join(wanted).tap { it.dirname.mkpath }.write("a third file")

      described_class.restore!(backup)

      expect(emma.reload.relative_path).to eq(wanted.sub(/\.epub\z/, " (2).epub"))
      expect(File.read(emma.absolute_path)).to eq("content of Emma")
      expect(File.read(Pathname(library.path).join("Austen/Emma.epub"))).to eq("another file")
    end

    it "rescans the library for a file removed before the book was kept" do
      backup = FileBackups.stash!(emma.absolute_path, reason: "removed", details: { book_id: emma.id, title: "Emma" })
      emma.destroy!

      expect { described_class.restore!(backup) }.to have_enqueued_job(LibraryScanJob).with(library)
      expect(File.read(Pathname(library.path).join("Austen/Emma.epub"))).to eq("content of Emma")
    end

    it "refuses when the library became read-only" do
      external = create(:library, kind: :external, writable: true, path: external_root.join("rw").tap(&:mkpath).to_s)
      backup = described_class.move!(add_book(title: "Walden", library: external))
      external.update_columns(writable: false)

      expect { described_class.restore!(backup) }.to raise_error(Trash::Refused)
      expect(File.exist?(backup.backup_path)).to be true
    end
  end

  describe ".delete!" do
    it "deletes the stashed file, the record and the book" do
      backup = described_class.move!(emma)

      described_class.delete!(backup)

      expect(File.exist?(backup.backup_path)).to be false
      expect(File.exist?(File.dirname(backup.backup_path))).to be false
      expect(FileBackup.exists?(backup.id)).to be false
      expect(Book.exists?(emma.id)).to be false
    end
  end

  describe ".purge!" do
    it "deletes entries older than the retention period only" do
      old = travel_to(31.days.ago) { described_class.move!(emma) }
      recent = described_class.move!(add_book(title: "Persuasion"))

      described_class.purge!

      expect(FileBackup.exists?(old.id)).to be false
      expect(FileBackup.exists?(recent.id)).to be true
    end

    it "reads the retention period from SNUGREAD_TRASH_DAYS" do
      old = travel_to(3.days.ago) { described_class.move!(emma) }

      with_env("SNUGREAD_TRASH_DAYS" => "2") { described_class.purge! }

      expect(FileBackup.exists?(old.id)).to be false
    end
  end

  def with_env(vars)
    previous = vars.keys.to_h { [ it, ENV[it] ] }
    ENV.update(vars)
    yield
  ensure
    ENV.update(previous)
  end
end
