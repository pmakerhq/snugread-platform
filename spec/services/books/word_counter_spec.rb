require "rails_helper"

RSpec.describe Books::WordCounter, :library_roots do
  let(:library) { create(:library, kind: :external, path: external_root.to_s) }

  def book_for(format, name, **attrs) = create(:book, library: library, format: format, relative_path: name, **attrs)
  def xhtml(text) = "<html><body><p>#{text}</p></body></html>"

  # files: name => xhtml, all in the manifest; spine: itemref XML.
  def spine_epub(name, spine:, files:)
    manifest = files.keys.map { |f| %(<item id="#{f.tr('.', '_')}" href="#{f}" media-type="application/xhtml+xml"#{' properties="nav"' if f == 'nav.xhtml'}/>) }.join
    path = build_epub(external_root.join(name), metadata: "<dc:title>T</dc:title>", manifest: manifest, entries: files.transform_keys { "OEBPS/#{_1}" })
    Zip::File.open(path) do |zip|
      opf = zip.read("OEBPS/content.opf").sub("</manifest>", "</manifest><spine>#{spine}</spine>")
      zip.get_output_stream("OEBPS/content.opf") { _1.write opf }
    end
  end

  it "counts spine text, skipping nav and non-linear items" do
    spine_epub("b.epub", spine: %(<itemref idref="c1_xhtml"/><itemref idref="nav_xhtml"/><itemref idref="c2_xhtml" linear="no"/>),
                         files: { "c1.xhtml" => xhtml("one two three four " * 15), "nav.xhtml" => xhtml("skip skip skip"), "c2.xhtml" => xhtml("skip") })
    book = book_for("epub", "b.epub")

    described_class.call(book)

    expect(book.word_count).to eq(60)
  end

  it "counts characters for languages without spaces" do
    spine_epub("zh.epub", spine: %(<itemref idref="c1_xhtml"/>), files: { "c1.xhtml" => xhtml("你好世界" * 30) })
    book = book_for("epub", "zh.epub", language: "zh")

    described_class.call(book)

    expect(book.word_count).to eq(60)
  end

  it "falls back to the spine size for image-only EPUBs" do
    spine_epub("img.epub", spine: %(<itemref idref="c1_xhtml"/><itemref idref="c2_xhtml"/>),
                           files: { "c1.xhtml" => "<html><body><img src='a.png'/></body></html>", "c2.xhtml" => "<html><body><img src='b.png'/></body></html>" })
    book = book_for("epub", "img.epub")

    described_class.call(book)
    book.save!

    expect(book).to have_attributes(word_count: nil, page_count: 2, estimated_reading_minutes: 1)
  end

  it "counts the text layer of a PDF" do
    Snugread::SampleBooks.pdf(external_root.join("a.pdf"), title: "Hello World", pages: 15)
    book = book_for("pdf", "a.pdf")

    described_class.call(book)

    expect(book.word_count).to eq(15 * 4) # "Hello World - page N"
    expect(book.image_only).to be(false)
  end

  it "leaves word_count nil and flags image_only for a PDF with almost no text layer" do
    Snugread::SampleBooks.pdf(external_root.join("scan.pdf"), title: "Scan", pages: 2)
    book = book_for("pdf", "scan.pdf", page_count: 2)

    described_class.call(book)

    expect(book).to have_attributes(word_count: nil, page_count: 2, image_only: true)
  end

  it "flags image_only for a PDF without any text layer" do
    book = book_for("pdf", "scan.pdf", page_count: 2)
    allow(Books::TextExtractor).to receive(:each_chunk)

    described_class.call(book)

    expect(book.image_only).to be(true)
  end

  it "leaves comics untouched" do
    expect(described_class.call(book_for("cbz", "c.cbz")).word_count).to be_nil
  end

  describe "MOBI and AZW3" do
    def mobi_book(name, format = "mobi", **options)
      sample_books.mobi(external_root.join(name), chapters: 3, **options)
      book_for(format, name)
    end

    it "counts the words of an uncompressed MOBI" do
      book = mobi_book("plain.mobi")

      described_class.call(book)

      expect(book.word_count).to be > 500
    end

    it "counts the same words through PalmDOC compression, trailing entries and AZW3" do
      plain = mobi_book("plain.mobi").tap { described_class.call(_1) }
      packed = mobi_book("packed.azw3", "azw3", compression: 2, trailing: true).tap { described_class.call(_1) }

      expect(packed.word_count).to eq(plain.word_count)
    end

    it "leaves the count blank for DRM, HUFF/CDIC and corrupt text without failing" do
      [ mobi_book("drm.mobi", encryption: 2), mobi_book("huff.mobi", compression: 17_480) ].each do |book|
        expect { described_class.call(book) }.not_to raise_error
        expect(book.word_count).to be_nil
      end
      File.binwrite(external_root.join("bad.mobi"), "BOOKMOBI junk")
      bad = book_for("mobi", "bad.mobi")
      expect { described_class.call(bad) }.not_to raise_error
      expect(bad.word_count).to be_nil
    end
  end
end
