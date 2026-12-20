require "rails_helper"

RSpec.describe Extractors::Pdf do
  let(:dir) { Pathname(Dir.mktmpdir) }

  after { FileUtils.remove_entry(dir) }

  def extract(info: nil, **options)
    described_class.call(sample_books.pdf(dir.join("book.pdf"), title: "The Title", author: "Ann Writer", info:, **options))
  end

  def hex16(text) = "<FEFF#{text.encode('UTF-16BE').unpack1('H*')}>"

  it "reads title, authors and page count from the info dictionary" do
    result = extract(author: "Ann Writer; Smith, Bob", pages: 4)
    expect(result).to have_attributes(
      title: "The Title",
      authors: [ { name: "Ann Writer", sort_name: "Writer, Ann", role: "author" },
                 { name: "Bob Smith", sort_name: "Smith, Bob", role: "author" } ],
      page_count: 4
    )
  end

  it "reads subject and keywords, never the creation date as publication date" do
    result = extract(info: "/Subject (A tale.) /Keywords (sea, ships; Sea) /CreationDate (D:20010203120000+01'00')")
    expect(result).to have_attributes(description: "A tale.", subjects: %w[sea ships], published_on: nil)
  end

  it "returns a blank result for an empty info dictionary" do
    expect(extract(info: "")).to have_attributes(title: nil, authors: [], description: nil, subjects: [], published_on: nil, page_count: 3)
  end

  it "handles a PDF with no pages" do
    expect(extract(pages: 0)).to have_attributes(page_count: 0, cover: nil)
  end

  it "decodes UTF-16BE strings with a BOM" do
    expect(extract(info: "/Title #{hex16('Les Misérables')} /Author #{hex16('Victor Hugo')}")).to have_attributes(
      title: "Les Misérables", authors: [ a_hash_including(name: "Victor Hugo") ]
    )
  end

  it "decodes PDFDocEncoding bytes and scrubs invalid ones" do
    expect(extract(info: "/Title <4D6973E9726162BD6C65>").title).to eq("Misérab½le")
    expect(extract(info: "/Title <4162FF63>").title).to be_valid_encoding
  end

  describe "junk values" do
    [ "untitled", "Untitled", "Unknown", "Microsoft Word - foo.docx", "report.doc", "Book.indd", "thesis.tex", "scan.pdf" ].each do |junk|
      it "treats #{junk.inspect} as blank" do
        result = extract(info: "/Title (#{junk}) /Author (#{junk})")
        expect(result).to have_attributes(title: nil, authors: [])
      end
    end
  end

  describe "errors" do
    it "raises DrmProtected for a password-protected PDF" do
      path = sample_books.pdf(dir.join("locked.pdf"), title: "Locked", encrypted: true)
      expect { described_class.call(path) }.to raise_error(Extractors::DrmProtected) { |e|
        expect(e.key).to eq(:pdf_encrypted)
        expect(e.translate(locale: :fr)).to include("chiffré")
      }
    end

    it "raises UnreadableFile for a file that is not a PDF" do
      path = dir.join("fake.pdf").tap { _1.write("not a pdf at all") }
      expect { described_class.call(path) }.to raise_error(Extractors::UnreadableFile) { |e| expect(e.key).to eq(:pdf_malformed) }
    end

    describe "broken cross-reference table", skip: (Open3.capture2e("pdfinfo", "-v").last.nil? rescue "pdfinfo is not installed") do
      let(:path) { sample_books.pdf(dir.join("rewritten.pdf"), title: "Le Papyrus de Cesar", author: "Rene Goscinny; Albert Uderzo", pages: 2, broken_xref: true) }

      it "is rejected by pdf-reader the way real files are" do
        expect { PDF::Reader.new(path.to_s) }.to raise_error(PDF::Reader::MalformedPDFError, /xref table not found/)
      end

      it "falls back to Poppler: info dictionary and page count, with the pdf_malformed warning" do
        expect(described_class.call(path)).to have_attributes(
          title: "Le Papyrus de Cesar", authors: [ a_hash_including(name: "Rene Goscinny"), a_hash_including(name: "Albert Uderzo") ],
          page_count: 2, published_on: nil, warning: :pdf_malformed
        )
      end

      it "reads subject and keywords, never the creation date" do
        path = sample_books.pdf(dir.join("info.pdf"), title: "x", broken_xref: true,
          info: "/Title #{hex16('Astérix')} /Subject (A tale.) /Keywords (sea, ships) /CreationDate (D:20010203120000+01'00')")
        expect(described_class.call(path)).to have_attributes(title: "Astérix", description: "A tale.", subjects: %w[sea ships], published_on: nil)
      end

      it "raises pdf_malformed when Poppler cannot open it either" do
        allow(Open3).to receive(:popen3).and_raise(Errno::ENOENT)
        expect { described_class.call(path) }.to raise_error(Extractors::UnreadableFile) { |e| expect(e.key).to eq(:pdf_malformed) }
      end
    end

    it "raises UnreadableFile for a truncated PDF" do
      path = sample_books.pdf(dir.join("cut.pdf"), title: "Cut")
      path.binwrite(path.binread.byteslice(0, 120))
      expect { described_class.call(path) }.to raise_error(Extractors::UnreadableFile)
    end
  end

  describe "cover" do
    it "renders page 1 as a PNG no wider than 1200px", skip: (Open3.capture2e("pdftoppm", "-v").last.nil? rescue "pdftoppm is not installed") do
      cover = extract(pages: 2).cover
      expect(cover).to include(filename: "cover.png", content_type: "image/png")
      expect(Vips::Image.new_from_buffer(cover[:io].read, "").width).to be <= 1200
    end

    it "stays nil and logs a warning when pdftoppm is missing" do
      allow(Open3).to receive(:popen3).and_raise(Errno::ENOENT)
      allow(Rails.logger).to receive(:warn)
      result = extract
      expect(result).to have_attributes(cover: nil, title: "The Title")
      expect(Rails.logger).to have_received(:warn).with(/cover not rendered/)
    end
  end
end
