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

  it "ignores formats it cannot write (MOBI, CBR)" do
    mobi = Pathname(library.path).join("doc.mobi")
    sample_books.mobi(mobi, title: "Doc")
    other = create(:book, library: library, relative_path: "doc.mobi", format: "mobi", title: "Changed", locked_fields: [ "title" ], status: "ready",
                          checksum: Digest::SHA256.file(mobi).hexdigest)
    bytes = mobi.binread

    expect { run(other) }.not_to change(FileBackup, :count)

    expect(mobi.binread).to eq(bytes)
  end

  def on_disk(relative)
    file = Pathname(library.path).join(relative)
    yield file
    create(:book, library:, relative_path: relative, format: File.extname(relative).delete("."), status: "ready",
                  checksum: Digest::SHA256.file(file).hexdigest, file_size: file.size, file_mtime: file.mtime)
  end

  def confirm(book, **values)
    book.assign_metadata(Extractors::Result.new(**values), source: "bnf")
  end

  it "writes values a provider confirmed into a CBZ ComicInfo.xml, keeping its other elements" do
    Setting.instance.update!(write_corrections: true)
    comic = on_disk("Ariol 01.cbz") { build_cbz(_1, info: comic_info("<Title>Ariol 01</Title><Writer>CBZ Converter</Writer><Notes>Scanned</Notes>")) }
    comic.assign_metadata(Extractors::Result.new(title: "Ariol 01", series: "Ariol", series_position: 1), source: "path")
    confirm(comic, title: "Les trois baudets", authors: [ { name: "Emmanuel Guibert", sort_name: nil, role: "author" } ], isbn: "9782747044622")
    file = Pathname(library.path).join("Ariol 01.cbz")
    original = file.binread

    expect { run(comic) }.to change(FileBackup, :count).by(1)

    result = Extractors::Cbz.call(file)
    expect(result).to have_attributes(title: "Les trois baudets", isbn: "9782747044622", series: nil, page_count: 3)
    expect(result.authors.map { _1[:name] }).to eq([ "Emmanuel Guibert" ])
    expect(Zip::File.open(file.to_s) { _1.read("ComicInfo.xml") }).to include("<Notes>Scanned</Notes>")
    expect(File.binread(FileBackup.last.backup_path)).to eq(original)
    expect { run(comic.reload) }.not_to change(FileBackup, :count)
  end

  it "writes the series name and number into a CBZ" do
    comic = on_disk("Ariol 03.cbz") { build_cbz(_1, info: comic_info("<Title>Bisbille fait mouche</Title>")) }
    comic.update!(series: Series.for_name("Ariol"), series_position: 3, locked_fields: %w[ series series_position ])

    expect { run(comic) }.to change(FileBackup, :count).by(1)

    result = Extractors::Cbz.call(Pathname(library.path).join("Ariol 03.cbz"))
    expect(result).to have_attributes(series: "Ariol", series_position: 3)
  end

  it "creates the ComicInfo.xml of a CBZ that has none" do
    comic = on_disk("plain.cbz") { build_cbz(_1) }
    comic.update!(title: "Edited", locked_fields: [ "title" ])

    run(comic)

    expect(Extractors::Cbz.call(Pathname(library.path).join("plain.cbz")).title).to eq("Edited")
  end

  it "writes a PDF's info dictionary with qpdf" do
    Setting.instance.update!(write_corrections: true)
    pdf = on_disk("scan.pdf") { sample_books.pdf(_1, title: "scan", author: "CBZ and CBR to PDF Converter") }
    confirm(pdf, title: "Le Tour de Gaule", authors: [ { name: "René Goscinny", sort_name: nil, role: "author" }, { name: "Albert Uderzo", sort_name: nil, role: "author" } ])

    expect { run(pdf) }.to change(FileBackup, :count).by(1)

    result = Extractors::Pdf.call(Pathname(library.path).join("scan.pdf"))
    expect(result.title).to eq("Le Tour de Gaule")
    expect(result.authors.map { _1[:name] }).to eq([ "René Goscinny", "Albert Uderzo" ])
    expect(result.page_count).to eq(3)
  end

  {
    "without an information dictionary" => "",
    "with the dictionary inside the trailer" => "/Info << /Title (scan) /Producer (Scanner) >>",
    "whose information entry leads nowhere" => "/Info 99 0 R",
    "whose information entry is not a dictionary" => "/Info [ 1 2 ]"
  }.each do |description, info|
    it "writes into a PDF #{description}" do
      pdf = on_disk("scan.pdf") do |file|
        sample_books.pdf(file, title: "scan")
        file.binwrite(file.binread.sub("/Info 3 0 R", info))
      end
      pdf.update!(title: "Rocky Luke, banlieue West", locked_fields: [ "title" ])

      expect { run(pdf) }.to change(FileBackup, :count).by(1)

      result = Extractors::Pdf.call(Pathname(library.path).join("scan.pdf"))
      expect(result).to have_attributes(title: "Rocky Luke, banlieue West", page_count: 3)
    end
  end

  it "writes corrections only with the setting on, and never an unconfirmed AI guess" do
    book.assign_metadata(Extractors::Result.new(publisher: "Found Press"), source: "open_library")
    book.assign_metadata(Extractors::Result.new(language: "fr"), source: "ai")
    Setting.instance.update!(write_corrections: false)

    expect { run }.not_to change(FileBackup, :count)

    Setting.instance.update!(write_corrections: true)
    run(book.reload)

    result = Extractors::Epub.call(path)
    expect(result.publisher).to eq("Found Press")
    expect(result.language).to eq("en")
  end

  it "is enqueued after enrichment when corrections are written, in writable libraries only" do
    Setting.instance.update!(write_corrections: true)
    job = MetadataEnrichmentJob.new

    expect { job.finish(book, 1) }.to have_enqueued_job(described_class).with(book)

    external = create(:library, kind: "external", path: external_root.to_s, writable: false)
    other = create(:book, library: external, relative_path: "x.epub", status: "ready")
    expect { job.finish(other, 1) }.not_to have_enqueued_job(described_class)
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

  it "is enqueued by a user edit in a writable library only" do
    expect { book.assign_metadata(Books::MetadataForm.new(book, { title: "Edited" }), source: "user") }.to have_enqueued_job(described_class).with(book)

    expect { book.assign_metadata(Extractors::Result.new(title: "From file", language: "fr"), source: "file") }.not_to have_enqueued_job(described_class)
  end
end
