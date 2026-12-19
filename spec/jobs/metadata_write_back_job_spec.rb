require "rails_helper"

RSpec.describe MetadataWriteBackJob, :backup_root, :library_roots do
  let(:library) { create(:library) }
  let(:path) { Pathname(library.path).join("emma.epub") }
  let!(:book) do
    sample_books.epub(path, title: "Emma", author: "Jane Austen")
    create(:book, library: library, relative_path: "emma.epub", title: "Emma", sort_title: "Emma", status: "ready",
                  checksum: Digest::SHA256.file(path).hexdigest, file_size: path.size, file_mtime: path.mtime)
  end

  def edit(title: "Emma, Revised")
    book.update!(title:, locked_fields: [ "title" ])
  end

  def run(book = self.book) = described_class.perform_now(book)
  def title_in_file = Extractors::Epub.call(path).title

  it "writes the edit, backs up the original and refreshes the book so the next scan sees no change" do
    edit
    original = path.binread

    expect { run }.to change(FileBackup, :count).by(1)

    expect(title_in_file).to eq("Emma, Revised")
    backup = FileBackup.last
    expect(backup).to have_attributes(book: book, reason: "write_back", details: { "fields" => [ "title" ] })
    expect(File.binread(backup.backup_path)).to eq(original)
    expect(book.reload).to have_attributes(checksum: Digest::SHA256.file(path).hexdigest, file_size: path.size)
    expect(book.file_mtime).to eq(path.mtime.floor(6))
  end

  it "is idempotent: a second run neither backs up nor rewrites" do
    edit
    run
    written = path.binread

    expect { run(book.reload) }.not_to change(FileBackup, :count)

    expect(path.binread).to eq(written)
  end

  it "does nothing when no field was edited" do
    expect { run }.not_to change(FileBackup, :count)
  end

  it "never touches a read-only library" do
    external = create(:library, kind: :external, path: external_root.to_s, writable: false)
    sample_books.epub(external_root.join("emma.epub"), title: "Emma", author: "Jane Austen")
    file = external_root.join("emma.epub")
    other = create(:book, library: external, relative_path: "emma.epub", title: "Changed", locked_fields: [ "title" ], status: "ready",
                          checksum: Digest::SHA256.file(file).hexdigest, file_size: file.size, file_mtime: file.mtime)
    bytes = file.binread
    mtime = file.mtime

    expect { run(other) }.not_to change(FileBackup, :count)

    expect(file.binread).to eq(bytes)
    expect(file.mtime).to eq(mtime)
  end

  it "ignores other formats" do
    pdf = Pathname(library.path).join("doc.pdf")
    sample_books.pdf(pdf, title: "Doc")
    other = create(:book, library: library, relative_path: "doc.pdf", format: "pdf", title: "Changed", locked_fields: [ "title" ], status: "ready",
                          checksum: Digest::SHA256.file(pdf).hexdigest)
    bytes = pdf.binread

    expect { run(other) }.not_to change(FileBackup, :count)

    expect(pdf.binread).to eq(bytes)
  end

  it "leaves the original byte-identical when the written file does not read back" do
    edit
    original = path.binread
    allow(Epub::MetadataWriter).to receive(:call).and_wrap_original do |method, source, target, *args, **options|
      method.call(source, target, *args, **options)
      File.binwrite(target, "not an epub")
    end

    expect { run }.to raise_error(StandardError)

    expect(path.binread).to eq(original)
    expect(book.reload.checksum).to eq(Digest::SHA256.hexdigest(original))
    expect(FileBackup.last.reason).to eq("write_back")
  end

  it "aborts when the file changed outside SnugRead and asks for a scan" do
    edit
    sample_books.epub(path, title: "Other", author: "Someone")
    changed = path.binread

    expect { run }.to have_enqueued_job(LibraryScanJob).with(library)

    expect(FileBackup.count).to eq(0)

    expect(path.binread).to eq(changed)
  end

  it "never writes a protected file and says so" do
    edit
    allow(Extractors::Epub).to receive(:call).and_raise(Extractors::DrmProtected)
    original = path.binread

    expect { run }.not_to change(FileBackup, :count)

    expect(path.binread).to eq(original)
  end

  it "ignores a library switched to read-only while queued" do
    edit
    allow_any_instance_of(Library).to receive(:writable?).and_return(false) # rubocop:disable RSpec/AnyInstance
    original = path.binread

    run

    expect(path.binread).to eq(original)
  end

  it "is enqueued by a user edit of an EPUB in a writable library only" do
    expect { book.assign_metadata(Books::MetadataForm.new(book, { title: "Edited" }), source: "user") }.to have_enqueued_job(described_class).with(book)

    expect { book.assign_metadata(Extractors::Result.new(title: "From file", language: "fr"), source: "file") }.not_to have_enqueued_job(described_class)
  end
end
