require "rails_helper"

RSpec.describe BookUpload, :library_roots do
  let(:library) { create(:library) }
  let(:dir) { Pathname(Dir.mktmpdir("snugread-upload")) }

  after { FileUtils.rm_rf(dir) }

  def upload(name = "Sample Novel.epub", content: nil, &build)
    path = dir.join(SecureRandom.hex(4), name)
    FileUtils.mkdir_p(path.dirname)
    content ? File.binwrite(path, content) : (build || ->(p) { sample_books.epub(p, title: "Sample Novel", author: "Jane Doe") }).call(path)
    described_class.new(library: library, file: Rack::Test::UploadedFile.new(path, "application/octet-stream"))
  end

  def tmp_files = Dir.glob(File.join(library.path, ".snugread-tmp", "*"))

  it "stores a valid EPUB at its layout path with a pending book and queues analysis" do
    result = nil
    expect { result = upload.call }.to have_enqueued_job(BookAnalysisJob)

    expect(result).to be_created
    book = result.book
    expect(book).to have_attributes(status: "pending", format: "epub", title: "Sample Novel", checksum: match(/\A\h{64}\z/))
    expect(book.relative_path).to eq("Unknown Author/Sample Novel/Sample Novel - Unknown Author.epub")
    expect(File.file?(book.absolute_path)).to be true
    expect(tmp_files).to be_empty
  end

  it "does not write the received file a second time" do
    allow(FileUtils).to receive(:cp).and_call_original
    received = dir.join("received").tap { |path| sample_books.epub(path, title: "Sample Novel", author: "Jane Doe") }
    inode = received.stat.ino
    file = received.open("rb") { ActionDispatch::Http::UploadedFile.new(tempfile: _1, filename: "a.epub") }

    book = described_class.new(library:, file:).call.book

    expect(FileUtils).not_to have_received(:cp)
    expect(File.stat(book.absolute_path).ino).to eq(inode)
  end

  it "copies the received file when the library is on another disk" do
    allow(File).to receive(:link).and_wrap_original do |original, from, to|
      raise Errno::EXDEV if from.to_s.exclude?(".snugread-tmp")

      original.call(from, to)
    end
    result = upload.call

    expect(result).to be_created
    expect(Digest::SHA256.file(result.book.absolute_path).hexdigest).to eq(result.book.checksum)
    expect(tmp_files).to be_empty
  end

  it "suffixes the path on collision" do
    upload.call
    second = upload("Sample Novel.epub") { |p| sample_books.epub(p, title: "Other", author: "Jane Doe") }.call

    expect(second.book.relative_path).to end_with("Sample Novel - Unknown Author (2).epub")
  end

  it "rejects files over the size limit" do
    stub_const("ENV", ENV.to_h.merge("SNUGREAD_MAX_UPLOAD_SIZE" => "10"))

    result = upload.call

    expect(result.status).to eq(:invalid)
    expect(result.message).to include("larger than")
    expect(Book.count).to eq(0)
  end

  it "rejects unsupported content whatever the extension" do
    result = upload("fake.epub", content: "just text").call

    expect(result).to have_attributes(status: :invalid, message: "Not a supported book file")
    expect(tmp_files).to be_empty
  end

  it "rejects an empty file" do
    expect(upload("empty.epub", content: "").call.message).to eq("The file is empty.")
  end

  it "stores a renamed file with the extension of its detected format" do
    result = upload("book.epub") { |p| sample_books.pdf(p, title: "Real PDF") }.call

    expect(result.book.format).to eq("pdf")
    expect(result.book.relative_path).to end_with(".pdf")
  end

  it "reports an exact duplicate in any library and stores nothing" do
    first = upload.call.book
    other = create(:library)
    result = described_class.new(library: other, file: Rack::Test::UploadedFile.new(first.absolute_path, "application/epub+zip")).call

    expect(result).to be_duplicate
    expect(result.message).to eq("Already in #{library.name}: Sample Novel")
    expect(other.books.count).to eq(0)
  end

  it "restores a missing book with the same content" do
    book = upload.call.book
    File.delete(book.absolute_path)
    book.update!(status: "missing")

    result = upload.call

    expect(result).to be_created
    expect(result.book).to eq(book)
    expect(book.reload).to have_attributes(status: "pending")
    expect(Book.count).to eq(1)
    expect(File.file?(book.absolute_path)).to be true
  end

  it "keeps only the base name of a client path" do
    result = upload("../../evil.epub").call

    expect(Library.inside?(Pathname(result.book.absolute_path), Pathname(library.path))).to be true
  end

  it "removes the staged file and reports the error when the disk is full" do
    allow(File).to receive(:link).and_raise(Errno::ENOSPC)

    result = upload.call

    expect(result.message).to include("disk is full")
    expect(tmp_files).to be_empty
    expect(Book.count).to eq(0)
  end
end
