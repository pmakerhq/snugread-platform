require "rails_helper"

RSpec.describe EpubRepairJob, :backup_root, :library_roots do
  let(:library) { create(:library) }
  let(:user) { create(:user, :admin) }
  let(:path) { Pathname(library.path).join("emma.epub") }
  let!(:book) do
    sample_books.epub(path, title: "Emma", author: "Jane Austen", text: EpubDefects::CAFE)
    break_encoding(path)
    break_toc(path)
    create(:book, library: library, relative_path: "emma.epub", language: "en", checksum: Digest::SHA256.file(path).hexdigest, file_size: path.size, file_mtime: path.mtime)
  end

  def run(book = self.book) = described_class.perform_now(book, user)
  def repair = book.epub_repairs.sole

  it "repairs the file and reports every fix" do
    expect { run }.to have_enqueued_job(BookAnalysisJob).with(book)

    expect(repair).to have_attributes(status: "repaired", user: user)
    expect(repair.fixes.map { _1["code"] }.uniq).to contain_exactly("encoding_declaration", "broken_toc_link")
    expect(repair.issues_before.size).to be > repair.fixes.size - 1
    expect(repair.remaining).to be_empty
    expect(Epub::Diagnosis.call(path)).to be_empty
  end

  it "keeps the original in a backup linked to the book and refreshes the book so the next scan sees no change" do
    original = path.binread

    run

    backup = repair.file_backup
    expect(backup).to have_attributes(book: book, reason: "repair")
    expect(File.binread(backup.backup_path)).to eq(original)
    expect(book.reload).to have_attributes(checksum: Digest::SHA256.file(path).hexdigest, file_size: path.size)
    expect(book.file_mtime).to eq(path.mtime.floor(6))
  end

  it "is idempotent: a second run finds nothing to fix and makes no backup" do
    run
    expect { run(book.reload) }.not_to change(FileBackup, :count)

    expect(book.epub_repairs.recent.first.status).to eq("nothing_to_fix")
  end

  it "writes nothing and makes no backup when there is nothing to fix" do
    sample_books.epub(path, title: "Emma", author: "Jane Austen")
    book.update!(checksum: Digest::SHA256.file(path).hexdigest)
    before = path.binread

    expect { run }.not_to change(FileBackup, :count)

    expect(repair.status).to eq("nothing_to_fix")
    expect(path.binread).to eq(before)
  end

  it "leaves a missing language it cannot fill in remaining, without guessing" do
    sample_books.epub(path, title: "Emma", author: "Jane Austen")
    remove_language(path)
    book.update!(language: nil, checksum: Digest::SHA256.file(path).hexdigest)

    expect { run }.not_to change(FileBackup, :count)

    expect(repair.status).to eq("nothing_to_fix")
    expect(repair.remaining.map { _1["code"] }).to eq(%w[ missing_language ])
  end

  it "never modifies a read-only library" do
    external = create(:library, kind: :external, path: external_root.tap { _1.join("lib").mkpath }.join("lib").to_s)
    ext_path = Pathname(external.path).join("emma.epub")
    sample_books.epub(ext_path, title: "Emma", author: "Jane Austen")
    break_toc(ext_path)
    ext_book = create(:book, library: external, relative_path: "emma.epub", checksum: Digest::SHA256.file(ext_path).hexdigest)
    before = ext_path.binread

    expect { run(ext_book) }.not_to change(FileBackup, :count)

    expect(ext_book.epub_repairs.sole.status).to eq("skipped_read_only")
    expect(ext_path.binread).to eq(before)
  end

  it "fails without touching the file when it changed since the last scan" do
    book.update!(checksum: "0" * 64)
    before = path.binread

    run

    expect(repair).to have_attributes(status: "failed", error_message: "epub_repairs.errors.changed")
    expect(path.binread).to eq(before)
    expect(FileBackup.count).to eq(0)
  end

  it "fails on a protected file and never modifies it" do
    Zip::File.open(path.to_s) do |zip|
      zip.get_output_stream("META-INF/encryption.xml") do |io|
        io.write <<~XML
          <encryption xmlns="urn:oasis:names:tc:opendocument:xmlns:container" xmlns:enc="http://www.w3.org/2001/04/xmlenc#">
            <enc:EncryptedData><enc:EncryptionMethod Algorithm="http://example.com/drm"/><enc:CipherData><enc:CipherReference URI="OEBPS/chapter1.xhtml"/></enc:CipherData></enc:EncryptedData>
          </encryption>
        XML
      end
    end
    book.update!(checksum: Digest::SHA256.file(path).hexdigest)
    before = path.binread

    run

    expect(repair).to have_attributes(status: "failed", error_message: "epub_repairs.errors.protected")
    expect(path.binread).to eq(before)
  end

  it "fails on a file that is not an EPUB" do
    path.binwrite("not a zip")
    book.update!(checksum: Digest::SHA256.file(path).hexdigest)

    run

    expect(repair).to have_attributes(status: "failed", error_message: "epub_repairs.errors.unreadable")
  end

  it "leaves the original byte-identical when the repaired file cannot be read back" do
    allow(Extractors::Epub).to receive(:call).and_call_original
    allow(Extractors::Epub).to receive(:call).with(satisfy { _1.to_s.end_with?(".snugread-tmp") }).and_raise(Extractors::UnreadableFile.new(:invalid_package))
    before = path.binread

    run

    expect(repair).to have_attributes(status: "failed", error_message: "epub_repairs.errors.invalid_result")
    expect(path.binread).to eq(before)
    expect(Dir.children(path.dirname)).to eq([ "emma.epub" ])
  end

  it "reuses the pending record instead of creating another" do
    pending = book.epub_repairs.create!(user: user)

    run

    expect(book.epub_repairs.count).to eq(1)
    expect(pending.reload.status).to eq("repaired")
  end

  it "shares the library_files concurrency group, one job at a time per library" do
    expect(described_class.concurrency_group).to eq("library_files")
    expect(described_class.concurrency_limit).to eq(1)
  end
end
