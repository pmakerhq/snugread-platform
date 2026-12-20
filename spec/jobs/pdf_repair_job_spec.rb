require "rails_helper"

RSpec.describe PdfRepairJob, :backup_root, :library_roots, skip: (Open3.capture2e("qpdf", "--version").last.nil? rescue "qpdf is not installed") do
  let(:library) { create(:library) }
  let(:path) { Pathname(library.path).join("papyrus.pdf") }
  let!(:book) do
    sample_books.pdf(path, title: "Le Papyrus de Cesar", author: "Rene Goscinny", pages: 2, broken_xref: true)
    create(:book, library:, relative_path: "papyrus.pdf", format: "pdf", status: :failed, error_message: Book::PDF_MALFORMED,
                  checksum: Digest::SHA256.file(path).hexdigest, file_size: path.size, file_mtime: path.mtime)
  end

  def toast(text) = have_broadcasted_to("activity:admin").with { |data| expect(data).to include("toasts").and include(text) }

  it "rewrites the file with qpdf so pdf-reader opens it, then analyzes it again" do
    allow(Rails.logger).to receive(:warn).and_call_original
    expect { described_class.perform_now(book, "fr") }.to toast("réparé")
    # Any failure is logged: the message says why.
    expect(Rails.logger).not_to have_received(:warn).with(/PdfRepairJob/)
    expect(BookAnalysisJob).to have_been_enqueued.with(book)
    expect(PDF::Reader.new(path.to_s).page_count).to eq(2)
    expect(book.reload).to have_attributes(status: "pending", error_message: nil, activity: nil,
                                           checksum: Digest::SHA256.file(path).hexdigest, file_size: path.size)
  end

  it "backs the original up first, linked to the book" do
    original = path.binread

    described_class.perform_now(book)

    backup = FileBackup.sole
    expect(backup).to have_attributes(book: book, reason: "repair")
    expect(File.binread(backup.backup_path)).to eq(original)
  end

  it "leaves the original untouched when the result does not open, and says so" do
    allow(PDF::Reader).to receive(:new).and_raise(PDF::Reader::MalformedPDFError, "still broken")
    original = path.binread

    expect { described_class.perform_now(book) }.to toast("could not be repaired")
    expect(BookAnalysisJob).not_to have_been_enqueued
    expect(path.binread).to eq(original)
    expect(book.reload).to have_attributes(status: "failed", error_message: Book::PDF_MALFORMED, activity: nil)
  end

  it "never touches a read-only library" do
    external = create(:library, kind: :external, path: external_root.tap(&:mkpath).to_s)
    file = external_root.join("papyrus.pdf")
    FileUtils.cp(path, file)
    ext_book = create(:book, library: external, relative_path: "papyrus.pdf", format: "pdf", status: :failed,
                             error_message: Book::PDF_MALFORMED, checksum: Digest::SHA256.file(file).hexdigest)

    expect { described_class.perform_now(ext_book) }.not_to change(FileBackup, :count)
    expect(file.binread).to eq(path.binread)
  end

  it "refuses a file changed since the last scan" do
    book.update!(checksum: "0" * 64)

    expect { described_class.perform_now(book) }.not_to change(FileBackup, :count)
    expect(book.reload).to be_failed
  end
end
