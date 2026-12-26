require "rails_helper"

RSpec.describe BookAnalysisJob, :library_roots do
  include ActiveJob::TestHelper

  let(:book) { create(:book, library: create(:library)) }

  it "marks a book ready when no extractor exists" do
    allow(Extractors).to receive(:for).with("epub").and_return(nil)
    described_class.perform_now(book)
    expect(book.reload).to be_ready
  end

  it "runs the extractor of the format and stores its metadata" do
    extractor = Class.new { def self.call(_path) = Extractors::Result.new(title: "Extracted", authors: [ { name: "Ann Writer", sort_name: nil, role: "author" } ]) }
    stub_const("Extractors::Epub", extractor)

    described_class.perform_now(book)

    expect(book.reload).to have_attributes(title: "Extracted", status: "ready")
    expect(book.authors.map(&:name)).to eq([ "Ann Writer" ])
  end

  it "keeps a field edited by the user, and updates it again once unlocked", :aggregate_failures do
    stub_const("Extractors::Epub", Class.new { def self.call(_path) = Extractors::Result.new(title: "Extracted", publisher: "File Press") })
    form = Books::MetadataForm.new(book)
    form.assign_attributes(title: "Mine")
    form.save

    described_class.perform_now(book)
    expect(book.reload).to have_attributes(title: "Mine", publisher: "File Press")

    book.unlock_metadata("title")
    book.save!
    described_class.perform_now(book)
    expect(book.reload.title).to eq("Extracted")
  end

  describe "a file organized elsewhere" do
    let(:book) { create(:book, library: create(:library), title: "Organized", relative_path: "o.epub").tap { File.write(_1.absolute_path, "x") } }

    it "reads the file at the path the book has when the job runs" do
      stub_const("Extractors::Epub", Class.new { def self.call(path) = Extractors::Result.new(publisher: File.basename(path)) })
      described_class.perform_later(book)
      BookOrganizeJob.perform_now(book)

      perform_enqueued_jobs(only: described_class)

      expect(book.reload).to have_attributes(status: "ready", publisher: File.basename(book.relative_path))
    end

    it "analyzes again when the file moves while it is read, never marking the book failed" do
      moving = Class.new do
        def self.call(path)
          BookOrganizeJob.perform_now(Book.find_by!(relative_path: File.basename(path)))
          File.read(path)
        end
      end
      stub_const("Extractors::Epub", moving)

      expect { described_class.perform_now(book) }.to have_enqueued_job(described_class).with(book)
      expect(book.reload).to have_attributes(status: "pending", activity: nil)
    end
  end

  it "marks the book failed with the message when the extractor raises" do
    stub_const("Extractors::Epub", Class.new { def self.call(_path) = raise("bad zip") })

    expect { described_class.perform_now(book) }.not_to raise_error
    expect(book.reload).to have_attributes(status: "failed", error_message: "RuntimeError: bad zip")
    expect(book.analyzed_at).to be_within(5.seconds).of(Time.current)
  end

  it "clears the previous error and records the attempt time on success" do
    allow(Extractors).to receive(:for).with("epub").and_return(nil)
    book.update!(status: :failed, error_message: "boom", analyzed_at: 1.day.ago)

    described_class.perform_now(book)

    expect(book.reload).to have_attributes(status: "ready", error_message: nil)
    expect(book.analyzed_at).to be_within(5.seconds).of(Time.current)
  end

  it "retries transient busy errors" do
    stub_const("Extractors::Epub", Class.new { def self.call(_path) = raise(Errno::EBUSY) })

    described_class.perform_later(book)
    expect { perform_enqueued_jobs }.not_to raise_error
    expect(book.reload).not_to be_failed
  end

  it "retries a locked database instead of failing the book" do
    stub_const("Extractors::Epub", Class.new { def self.call(_path) = raise(ActiveRecord::StatementTimeout, "database is locked") })

    described_class.perform_later(book)
    expect { perform_enqueued_jobs }.not_to raise_error
    expect(book.reload).not_to be_failed
  end

  it "retries when the database is locked while the book is loaded, instead of losing the job" do
    described_class.perform_later(book)
    allow(GlobalID::Locator).to receive(:locate).and_raise(ActiveRecord::StatementTimeout, "database is locked")

    perform_enqueued_jobs(only: described_class)

    expect(enqueued_jobs.count { it["job_class"] == described_class.name }).to eq(1)
  end

  it "drops the job of a deleted book" do
    described_class.perform_later(book)
    book.destroy!

    expect { perform_enqueued_jobs(only: described_class) }.not_to raise_error
    expect(enqueued_jobs.select { it["job_class"] == described_class.name }).to be_empty
  end

  describe "with real EPUB files" do
    let(:library) { create(:library) }

    def epub_book(name, format: "epub", &build)
      path = Pathname(library.path).join(name)
      build.call(path)
      create(:book, library:, relative_path: name, format:)
    end

    it "extracts metadata and cover from a generated EPUB, twice without duplicates" do
      book = epub_book("vale.epub") { |path| Snugread::SampleBooks.epub(path, title: "The Gate of Vale", author: "Bastien Roy", series: "Chronicles of Vale", position: 1) }

      described_class.perform_now(book)
      expect(book.reload).to be_ready
      expect(book).to have_attributes(title: "The Gate of Vale", sort_title: "Gate of Vale", series_position: 1)
      expect(book.authors.map(&:sort_name)).to eq([ "Roy, Bastien" ])
      expect(book.series.name).to eq("Chronicles of Vale")
      expect(book.cover).to be_attached

      expect { described_class.perform_now(book) }.not_to change { [ Author.count, Series.count, ActiveStorage::Blob.count ] }
    end

    it "extracts metadata, page count and cover from a generated PDF" do
      book = epub_book("guide.pdf", format: "pdf") { |path| Snugread::SampleBooks.pdf(path, title: "Field Guide", author: "Ada Marlowe", pages: 5) }

      described_class.perform_now(book)
      expect(book.reload).to be_ready
      expect(book).to have_attributes(title: "Field Guide", page_count: 5)
      expect(book.authors.map(&:name)).to eq([ "Ada Marlowe" ])
      expect(book.cover).to be_attached if system("pdftoppm", "-v", out: File::NULL, err: File::NULL)
    end

    it "imports a PDF with a broken cross-reference table as ready, keeping the warning for a repair" do
      book = epub_book("papyrus.pdf", format: "pdf") do |path|
        Snugread::SampleBooks.pdf(path, title: "Le Papyrus de Cesar", author: "Rene Goscinny", pages: 2, broken_xref: true)
      end

      described_class.perform_now(book)
      expect(book.reload).to have_attributes(status: "ready", title: "Le Papyrus de Cesar", page_count: 2, error_message: Book::PDF_MALFORMED)
      expect(book.authors.map(&:name)).to eq([ "Rene Goscinny" ])
      expect(book).to be_repairable_pdf
    end

    it "re-analyzes once the PDFs that failed on a broken cross-reference table" do
      malformed = epub_book("old.pdf", format: "pdf") { |path| Snugread::SampleBooks.pdf(path, title: "Old", broken_xref: true) }
      malformed.update!(status: :failed, error_message: Book::PDF_MALFORMED)
      create(:book, library:, relative_path: "other.pdf", format: "pdf", status: :failed, error_message: "extractors.errors.pdf_encrypted")

      expect { described_class.reanalyze_malformed_pdfs }.to have_enqueued_job(described_class).exactly(:once).with(malformed)
      expect(malformed.reload).to be_pending
      perform_enqueued_jobs(only: described_class)
      expect(malformed.reload).to have_attributes(status: "ready", title: "Old")
      expect { described_class.reanalyze_malformed_pdfs }.not_to have_enqueued_job(described_class)
    end

    describe "junk metadata stored before" do
      let(:tool) { Author.for_name("CBZ and CBR to PDF Converter") }
      let(:real) { Author.for_name("René Goscinny") }
      let(:book) do
        epub_book("Asterix - Le Papyrus de Cesar.pdf", format: "pdf") { |path| Snugread::SampleBooks.pdf(path, title: "x", text: false, info: "/Author (CBZ and CBR to PDF Converter)") }
          .tap { _1.update!(status: :ready, title: "Untitled", enriched_at: 1.day.ago, metadata_sources: { "title" => "file", "authors" => "file" }) }
          .tap { _1.book_authors.create!(author: tool, role: "author", position: 0) }
      end
      let(:mixed) do
        create(:book, library:, relative_path: "mixed.pdf", format: "pdf", status: :ready, metadata_sources: { "authors" => "file" }).tap do |mixed|
          mixed.book_authors.create!(author: tool, role: "author", position: 0)
          mixed.book_authors.create!(author: real, role: "author", position: 1)
        end
      end

      it "drops junk file authors and titles, deletes orphan authors and analyzes those books again" do
        expect { described_class.drop_junk_file_metadata }.to have_enqueued_job(described_class).with(book).and have_enqueued_job(described_class).with(mixed)
        expect(Author.exists?(tool.id)).to be false
        expect(mixed.reload).to have_attributes(authors: [ real ], metadata_sources: { "authors" => "file" })
        expect(book.reload).to have_attributes(status: "pending", enriched_at: nil, authors: [], metadata_sources: {})

        described_class.perform_now(book)
        expect(book.reload).to have_attributes(status: "ready", title: "Le Papyrus de Cesar", authors: [])
        expect { described_class.drop_junk_file_metadata }.not_to have_enqueued_job(described_class)
      end

      it "never touches a value the user entered" do
        edited = create(:book, library:, relative_path: "edited.pdf", format: "pdf", status: :ready, title: "Unknown", metadata_sources: { "title" => "user" })

        expect { described_class.drop_junk_file_metadata }.not_to have_enqueued_job(described_class).with(edited)
        expect(edited.reload.title).to eq("Unknown")
      end
    end

    it "names an image-only CBZ from its file name, then enrichment finds the authors and files it under its series" do
      book = epub_book("Ariol - Les trois baudets.cbz", format: "cbz") { |path| build_cbz(path) }
      create(:book, library:, relative_path: "other.epub").assign_metadata(Extractors::Result.new(series: "Ariol"), source: "file")

      described_class.perform_now(book)
      expect(book.reload).to have_attributes(title: "Les trois baudets", series_position: nil, activity: "enriching")
      expect(book.series.name).to eq("Ariol")
      expect(book.relative_path).to eq("Ariol - Les trois baudets.cbz")

      stub_bnf("bnf_ariol")
      perform_enqueued_jobs(only: [ MetadataEnrichmentJob, BookOrganizeJob ]) { MetadataEnrichmentJob.perform_now(book.id) }
      expect(book.reload.authors.map(&:name)).to eq([ "Emmanuel Guibert", "Marc Boutavant" ])
      expect(book.relative_path).to eq("Ariol/Ariol - Les trois baudets.cbz")
      expect(File).to exist(book.absolute_path)
    end

    it "times and names an image-only PDF like a comic and ignores its creation date" do
      book = epub_book("Ariol - Ce nigaud d agneau.pdf", format: "pdf") do |path|
        Snugread::SampleBooks.pdf(path, title: "x", pages: 127, text: false, info: "/Producer (iLovePDF) /CreationDate (D:20200101000000Z)")
      end

      described_class.perform_now(book)
      expect(book.reload).to have_attributes(image_only: true, page_count: 127, estimated_reading_minutes: 32, published_on: nil, title: "Ce nigaud d agneau")
      expect(book.series.name).to eq("Ariol")
      expect(book).to be_comic_like
    end

    it "repairs books analyzed before: series from the organizer's old name, no PDF creation date" do
      path = "Unknown Author/Ariol - Le canard cale (2020)/Ariol - Le canard cale - Unknown Author.pdf"
      book = epub_book(path, format: "pdf") { |file| Snugread::SampleBooks.pdf(file, title: "x", pages: 4, text: false, info: "/Producer (iLovePDF)") }
      book.update!(status: :ready, published_on: Date.new(2020, 1, 1), title: "Ariol - Le canard cale",
                   metadata_sources: { "title" => "path", "published_on" => "file" })
      create(:book, library:, relative_path: "done.epub", status: :ready, metadata_sources: { "authors" => "file" })

      expect { described_class.reanalyze_path_only_books }.to have_enqueued_job(described_class).exactly(:once).and have_enqueued_job(described_class).with(book)
      described_class.perform_now(book)
      expect(book.reload).to have_attributes(title: "Le canard cale", image_only: true)
      expect(book.series.name).to eq("Ariol")
    end

    it "keeps the book ready without a cover when pdftoppm is missing" do
      book = epub_book("guide.pdf", format: "pdf") { |path| Snugread::SampleBooks.pdf(path, title: "Field Guide") }
      allow(Open3).to receive(:popen3).and_raise(Errno::ENOENT)

      described_class.perform_now(book)
      expect(book.reload).to have_attributes(status: "ready", title: "Field Guide")
      expect(book.cover).not_to be_attached
    end

    it "keeps the fallback title when the PDF title is producer junk" do
      book = epub_book("Real Name.pdf", format: "pdf") { |path| Snugread::SampleBooks.pdf(path, title: "Microsoft Word - x.docx") }
      book.update!(title: "Real Name")

      described_class.perform_now(book)
      expect(book.reload).to have_attributes(title: "Real Name", status: "ready")
    end

    it "fails an encrypted PDF with a translated message" do
      book = epub_book("locked.pdf", format: "pdf") { |path| Snugread::SampleBooks.pdf(path, title: "Locked", encrypted: true) }

      expect { described_class.perform_now(book) }.not_to raise_error
      expect(book.reload).to have_attributes(status: "failed", error_message: "extractors.errors.pdf_encrypted")
    end

    it "fails a truncated EPUB with a stable i18n key" do
      book = epub_book("cut.epub") { |path| path.binwrite("PK\x03\x04".b + "x" * 40) }

      expect { described_class.perform_now(book) }.not_to raise_error
      expect(book.reload).to have_attributes(status: "failed", error_message: "extractors.errors.not_an_epub")
      expect(book.error_reason).to eq(I18n.t("extractors.errors.not_an_epub"))
    end

    it "fails a DRM protected EPUB" do
      book = epub_book("drm.epub") do |path|
        encryption = '<encryption xmlns="urn:oasis:names:tc:opendocument:xmlns:container" xmlns:enc="http://www.w3.org/2001/04/xmlenc#"><enc:EncryptedData><enc:EncryptionMethod Algorithm="aes"/><enc:CipherData><enc:CipherReference URI="OEBPS/c.xhtml"/></enc:CipherData></enc:EncryptedData></encryption>'
        build_epub(path, metadata: "<dc:title>T</dc:title>", entries: { "META-INF/encryption.xml" => encryption })
      end

      described_class.perform_now(book)
      expect(book.reload).to have_attributes(status: "failed", error_message: "extractors.errors.drm_protected")
    end

    %w[mobi azw3].each do |extension|
      it "extracts metadata and cover from a generated #{extension.upcase}" do
        book = epub_book("vale.#{extension}", format: extension) { |path| Snugread::SampleBooks.mobi(path, title: "The Gate of Vale", authors: [ "Bastien Roy" ]) }

        described_class.perform_now(book)
        expect(book.reload).to be_ready
        expect(book).to have_attributes(title: "The Gate of Vale", format: extension)
        expect(book.authors.map(&:sort_name)).to eq([ "Roy, Bastien" ])
        expect(book.cover).to be_attached
      end
    end

    describe "MOBI and AZW3 books read at the wrong offsets before" do
      def garbage_book(name, **attributes)
        epub_book(name, format: File.extname(name).delete(".")) { |path| Snugread::SampleBooks.mobi(path, title: "The Gate of Vale", authors: [ "Bastien Roy" ], language: nil) }
          .tap { _1.update!(status: :ready, title: "\u0002", language: "de", metadata_sources: { "title" => "file", "language" => "file" }, **attributes) }
      end

      it "analyzes ready and malformed books again, and no other" do
        ready = garbage_book("ready.mobi")
        malformed = garbage_book("malformed.azw3", status: :failed, error_message: "extractors.errors.mobi_malformed")
        garbage_book("drm.mobi", status: :failed, error_message: "extractors.errors.drm_protected")
        garbage_book("removed.mobi", removed_at: Time.current)
        create(:book, library:, relative_path: "other.epub", status: :ready)

        expect { described_class.reanalyze_mobi_books }.to have_enqueued_job(described_class).exactly(:twice)
        expect([ ready, malformed ].map { _1.reload.status }).to eq(%w[ready pending])

        perform_enqueued_jobs(only: described_class)
        [ ready, malformed ].each do |book|
          expect(book.reload).to have_attributes(status: "ready", title: "The Gate of Vale", language: "en", error_message: nil)
          expect(book.authors.map(&:name)).to eq([ "Bastien Roy" ])
          expect(book.cover).to be_attached
        end
      end

      it "looks the repaired books up online again, unless a user set their title and authors" do
        ready = garbage_book("ready.mobi", enriched_at: 1.day.ago)
        malformed = garbage_book("malformed.azw3", enriched_at: 1.day.ago, status: :failed, error_message: "extractors.errors.mobi_malformed")
        retitled = garbage_book("retitled.mobi", enriched_at: 1.day.ago, title: "Mine", locked_fields: %w[title], metadata_sources: { "title" => "user" })
        edited = garbage_book("edited.mobi", enriched_at: 1.day.ago, title: "Mine", locked_fields: %w[title authors],
                                             metadata_sources: { "title" => "user", "authors" => "user" })

        described_class.reanalyze_mobi_books
        perform_enqueued_jobs(only: described_class)
        [ ready, malformed, retitled ].each { expect(MetadataEnrichmentJob).to have_been_enqueued.with(_1.id) }
        expect(MetadataEnrichmentJob).not_to have_been_enqueued.with(edited.id)
      end

      it "drops a wrong language the file does not declare, and keeps what a user edited" do
        silent = garbage_book("silent.mobi")
        bytes = File.binread(silent.absolute_path)
        bytes[bytes.byteslice(78, 4).unpack1("N") + 0x5C, 4] = [ 0 ].pack("N")
        File.binwrite(silent.absolute_path, bytes)
        edited = garbage_book("edited.mobi", title: "Mine", language: "fr", locked_fields: %w[title language authors cover],
                                             metadata_sources: { "title" => "user", "language" => "user", "authors" => "user", "cover" => "user" })

        described_class.reanalyze_mobi_books
        perform_enqueued_jobs(only: described_class)
        expect(silent.reload).to have_attributes(title: "The Gate of Vale", language: nil)
        expect(edited.reload).to have_attributes(title: "Mine", language: "fr", authors: [], publisher: "Snug Press")
        expect(edited.cover).not_to be_attached
      end
    end

    it "fails a DRM protected MOBI" do
      book = epub_book("drm.mobi", format: "mobi") { |path| Snugread::SampleBooks.mobi(path, encryption: 2) }

      described_class.perform_now(book)
      expect(book.reload).to have_attributes(status: "failed", error_message: "extractors.errors.drm_protected")
    end

    it "fails a truncated MOBI with a stable i18n key" do
      book = epub_book("cut.mobi", format: "mobi") { |path| Snugread::SampleBooks.mobi(path).tap { File.truncate(_1, 100) } }

      expect { described_class.perform_now(book) }.not_to raise_error
      expect(book.reload).to have_attributes(status: "failed", error_message: "extractors.errors.mobi_malformed")
    end
  end

  describe "with comic archives" do
    let(:library) { create(:library) }
    let(:info) { comic_info("<Series>Tiny Heroes</Series><Number>2</Number><Writer>Ada Marlowe</Writer><Penciller>Bastien Roy</Penciller>") }

    def comic_book(name)
      path = Pathname(library.path).join(name)
      yield path
      create(:book, library:, relative_path: name, format: File.extname(name).delete("."))
    end

    {
      "cbz" => ->(spec, path, **opts) { spec.build_cbz(path, **opts) },
      "cbr" => ->(spec, path, **opts) { spec.build_cbr(path, **opts) }
    }.each do |format, build|
      it "analyzes a #{format.upcase}: ready, page count, cover and creators with roles" do
        skip "bsdtar is not installed" if format == "cbr" && !system("bsdtar --version", out: File::NULL, err: File::NULL)
        book = comic_book("tiny.#{format}") { |path| build.call(self, path, info:) }

        described_class.perform_now(book)
        expect(book.reload).to be_ready
        expect(book).to have_attributes(title: "Tiny Heroes #2", page_count: 3, series_position: 2)
        expect(book.series.name).to eq("Tiny Heroes")
        expect(book.cover).to be_attached
        expect(book.book_authors.order(:id).map { [ _1.author.name, _1.role ] }).to eq([ [ "Ada Marlowe", "writer" ], [ "Bastien Roy", "penciller" ] ])
      end
    end

    it "fails an image-less archive with a translatable message, without raising" do
      book = comic_book("empty.cbz") { |path| build_cbz(path, entries: { "readme.txt" => "hi" }) }

      expect { described_class.perform_now(book) }.not_to raise_error
      expect(book.reload).to have_attributes(status: "failed", error_message: "extractors.errors.archive_no_images")
    end

    it "fails an oversized entry" do
      stub_const("Extractors::ComicArchive::MAX_ENTRY_BYTES", 10)
      book = comic_book("big.cbz") { |path| build_cbz(path) }

      described_class.perform_now(book)
      expect(book.reload).to be_failed
      expect(book.error_message).to eq("extractors.errors.entry_too_large")
    end
  end

  describe "path inference" do
    let(:library) { create(:library) }

    def named_book(name, &build)
      path = Pathname(library.path).join(name)
      path.dirname.mkpath
      build.call(path)
      create(:book, library:, relative_path: name, format: File.extname(name).delete("."))
    end

    it "takes series, position and title from the file name when the file has none" do
      book = named_book("Tiny Heroes/Tiny Heroes #003 - First Flight.cbz") { |path| build_cbz(path) }

      described_class.perform_now(book)
      expect(book.reload).to have_attributes(series_position: 3, title: "First Flight")
      expect(book.series.name).to eq("Tiny Heroes")
      expect(book.metadata_sources).to include("series" => "path", "series_position" => "path", "title" => "path")
    end

    it "keeps the embedded series over the path" do
      book = named_book("Other 09 - Name.epub") { |path| Snugread::SampleBooks.epub(path, title: "The Gate of Vale", author: "Bastien Roy", series: "Chronicles of Vale", position: 1) }

      described_class.perform_now(book)
      expect(book.reload).to have_attributes(title: "The Gate of Vale", series_position: 1)
      expect(book.series.name).to eq("Chronicles of Vale")
      expect(book.metadata_sources).to include("series" => "file", "title" => "file")
    end

    it "leaves a user-locked series untouched" do
      book = named_book("Other 09 - Name.epub") { |path| path.binwrite("x") }
      book.update!(series: Series.for_name("Mine"), locked_fields: [ "series" ], metadata_sources: { "series" => "user" })

      described_class.perform_now(book)
      expect(book.reload.series.name).to eq("Mine")
      expect(book.series_position).to be_nil
    end
  end

  it "ignores missing books" do
    book.missing!
    described_class.perform_now(book)
    expect(book.reload).to be_missing
  end

  describe "reading time" do
    let(:library) { create(:library) }
    let(:epub) do
      Snugread::SampleBooks.epub(Pathname(library.path).join("t.epub"), title: "Counted", author: "Ann Writer")
      create(:book, library: library, relative_path: "t.epub")
    end

    it "stores word_count and estimated_reading_minutes" do
      described_class.perform_now(epub)

      expect(epub.reload.word_count).to be > 100
      expect(epub.estimated_reading_minutes).to eq((epub.word_count / 250.0).ceil)
    end

    it "does not fail the book when counting raises" do
      allow(Books::WordCounter).to receive(:call).and_raise("boom")

      described_class.perform_now(epub)

      expect(epub.reload).to be_ready
      expect(epub.word_count).to be_nil
    end
  end
end
