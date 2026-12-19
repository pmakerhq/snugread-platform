require "rails_helper"

RSpec.describe Extractors::Epub do
  let(:dir) { Pathname(Dir.mktmpdir) }
  let(:cover_manifest) { '<item id="img" href="cover.png" media-type="image/png" properties="cover-image"/>' }

  after { FileUtils.remove_entry(dir) }

  def extract(metadata, **options)
    described_class.call(build_epub(dir.join("book.epub"), metadata:, **options))
  end

  describe "title" do
    it "prefers the main title among several (EPUB3)" do
      result = extract(<<~XML)
        <dc:title id="t1">A Subtitle</dc:title>
        <dc:title id="t2">The Real Title</dc:title>
        <meta refines="#t1" property="title-type">subtitle</meta>
        <meta refines="#t2" property="title-type">main</meta>
      XML
      expect(result.title).to eq("The Real Title")
    end

    it "falls back to the first non-blank title" do
      expect(extract("<dc:title> </dc:title><dc:title>Second\n  line</dc:title>").title).to eq("Second line")
    end

    it "tolerates element ids with quotes" do
      expect(extract(%(<dc:title id="it's">Quoted</dc:title>)).title).to eq("Quoted")
    end
  end

  describe "authors" do
    it "keeps file order, roles and file-as (EPUB3 refines and EPUB2 attributes)" do
      result = extract(<<~XML)
        <dc:creator id="a1">Jane Austen</dc:creator>
        <meta refines="#a1" property="role" scheme="marc:relators">aut</meta>
        <meta refines="#a1" property="file-as">Austen, J.</meta>
        <dc:creator id="a2">Marie Dupont</dc:creator>
        <meta refines="#a2" property="role">trl</meta>
        <dc:creator opf:role="ill" opf:file-as="Blake, William">William Blake</dc:creator>
        <dc:creator>Plain Writer</dc:creator>
      XML
      expect(result.authors).to eq([
        { name: "Jane Austen", sort_name: "Austen, J.", role: "author" },
        { name: "Marie Dupont", sort_name: "Dupont, Marie", role: "trl" },
        { name: "William Blake", sort_name: "Blake, William", role: "ill" },
        { name: "Plain Writer", sort_name: "Writer, Plain", role: "author" }
      ])
    end

    it "derives the sort name of a 'Last, First' creator and keeps joined lists as one author" do
      result = extract("<dc:creator>Austen, Jane</dc:creator><dc:creator>A &amp; B</dc:creator><dc:creator>C and D</dc:creator>")
      expect(result.authors).to eq([
        { name: "Jane Austen", sort_name: "Austen, Jane", role: "author" },
        { name: "A & B", sort_name: "B, A &", role: "author" },
        { name: "C and D", sort_name: "D, C and", role: "author" }
      ])
    end
  end

  describe "series" do
    it "reads EPUB3 belongs-to-collection" do
      result = extract(<<~XML)
        <meta property="belongs-to-collection" id="c1">Chronicles of Vale</meta>
        <meta refines="#c1" property="collection-type">series</meta>
        <meta refines="#c1" property="group-position">2.5</meta>
      XML
      expect(result).to have_attributes(series: "Chronicles of Vale", series_position: BigDecimal("2.5"))
    end

    it "skips collections that are not series" do
      result = extract(<<~XML)
        <meta property="belongs-to-collection" id="c1">Omnibus</meta>
        <meta refines="#c1" property="collection-type">set</meta>
      XML
      expect(result.series).to be_nil
    end

    it "reads the legacy meta pair" do
      result = extract('<meta name="calibre:series" content="Orbit Files"/><meta name="calibre:series_index" content="01"/>')
      expect(result).to have_attributes(series: "Orbit Files", series_position: 1)
    end

    it "keeps position 0 and ignores junk" do
      expect(extract('<meta name="x:series" content="S"/><meta name="x:series_index" content="0"/>').series_position).to eq(0)
      expect(extract('<meta name="x:series" content="S"/><meta name="x:series_index" content="one"/>').series_position).to be_nil
    end
  end

  describe "scalar fields" do
    it "normalizes language, publisher, subjects" do
      result = extract(<<~XML)
        <dc:language>fr-CA</dc:language><dc:publisher> Gallimard </dc:publisher>
        <dc:subject>Love stories</dc:subject><dc:subject>love stories</dc:subject><dc:subject>England</dc:subject>
      XML
      expect(result).to have_attributes(language: "fr", publisher: "Gallimard", subjects: [ "Love stories", "England" ], page_count: nil)
    end

    {
      "1813" => Date.new(1813, 1, 1),
      "1813-01" => Date.new(1813, 1, 1),
      "1813-01-28T00:00:00+00:00" => Date.new(1813, 1, 28),
      "0101-01-01T00:00:00+00:00" => nil,
      "soon" => nil,
      "1813-13-45" => nil
    }.each do |text, expected|
      it "parses date #{text.inspect}" do
        expect(extract("<dc:date>#{text}</dc:date>").published_on).to eq(expected)
      end
    end

    it "prefers the publication event (EPUB2)" do
      result = extract('<dc:date opf:event="modification">2020-05-05</dc:date><dc:date opf:event="publication">1813-01-28</dc:date>')
      expect(result.published_on).to eq(Date.new(1813, 1, 28))
    end

    it "finds ISBNs by scheme, urn prefix or digits, and ignores other identifiers" do
      expect(extract('<dc:identifier opf:scheme="ISBN">0-306-40615-2</dc:identifier>').isbn).to eq("9780306406157")
      expect(extract("<dc:identifier>urn:isbn:978-0-306-40615-7</dc:identifier>").isbn).to eq("9780306406157")
      expect(extract("<dc:identifier>9780306406157</dc:identifier>").isbn).to eq("9780306406157")
      expect(extract("<dc:identifier>9780306406158</dc:identifier>").isbn).to be_nil
      expect(extract("<dc:identifier>urn:uuid:0b6a4c2e-1f3d-4e8a-9c7b-5d2e8f1a3b4c</dc:identifier><dc:identifier>http://www.gutenberg.org/ebooks/1342</dc:identifier><dc:identifier>B00ABCDEFG</dc:identifier>").isbn).to be_nil
    end

    it "turns an HTML description into plain text with paragraphs as newlines" do
      html = "&lt;p&gt;First &amp;amp; best.&lt;/p&gt;&lt;script&gt;alert(1)&lt;/script&gt;&lt;p&gt;Second&lt;br/&gt;line&lt;/p&gt;"
      expect(extract("<dc:description>#{html}</dc:description>").description).to eq("First & best.\nSecond\nline")
    end
  end

  describe "cover" do
    let(:png_entries) { { "OEBPS/cover.png" => EpubBuilder::PNG } }

    def cover_of(**options) = extract("<dc:title>T</dc:title>", **options).cover

    it "uses the EPUB3 cover-image item and sniffs the real type" do
      cover = cover_of(manifest: cover_manifest, entries: png_entries)
      expect(cover).to include(filename: "cover.png", content_type: "image/png")
      expect(cover[:io].read).to eq(EpubBuilder::PNG)
    end

    it "uses the EPUB2 cover meta" do
      cover = extract('<meta name="cover" content="img"/>', manifest: '<item id="img" href="cover.png" media-type="image/png"/>', entries: png_entries).cover
      expect(cover[:filename]).to eq("cover.png")
    end

    it "follows the guide reference to an XHTML page" do
      page = '<html xmlns="http://www.w3.org/1999/xhtml"><body><img src="img/pic.png"/></body></html>'
      cover = cover_of(guide: '<reference type="cover" href="cover.xhtml"/>',
                       entries: { "OEBPS/cover.xhtml" => page, "OEBPS/img/pic.png" => EpubBuilder::PNG })
      expect(cover[:filename]).to eq("pic.png")
    end

    it "falls back to a manifest image named cover" do
      cover = cover_of(manifest: '<item id="front-cover" href="a%20b/cover.png" media-type="image/png"/>', entries: { "OEBPS/a b/cover.png" => EpubBuilder::PNG })
      expect(cover[:filename]).to eq("cover.png")
    end

    it "ignores the manifest media type and non-image bytes" do
      expect(cover_of(manifest: cover_manifest, entries: { "OEBPS/cover.png" => "<svg/>" })).to be_nil
    end

    it "is nil when the file is missing or absent from the manifest" do
      expect(cover_of(manifest: cover_manifest)).to be_nil
      expect(cover_of).to be_nil
    end

    it "skips an oversized cover" do
      stub_const("Extractors::Epub::MAX_COVER_BYTES", 10)
      expect(cover_of(manifest: cover_manifest, entries: png_entries)).to be_nil
    end
  end

  describe "package location" do
    it "decodes an OPF path with spaces and encoded characters" do
      container = EpubBuilder::CONTAINER.sub("OEBPS/content.opf", "My%20Book/content%20x.opf")
      result = extract("<dc:title>Spaced</dc:title>", container:, opf_path: "My Book/content x.opf")
      expect(result.title).to eq("Spaced")
    end

    it "finds the OPF without container.xml" do
      expect(extract("<dc:title>No container</dc:title>", container: nil).title).to eq("No container")
    end

    it "reads a non-UTF-8 OPF" do
      path = dir.join("latin.epub")
      Zip::OutputStream.open(path.to_s) do |zip|
        zip.put_next_entry("META-INF/container.xml")
        zip.write EpubBuilder::CONTAINER
        zip.put_next_entry("OEBPS/content.opf")
        zip.write "<?xml version=\"1.0\" encoding=\"iso-8859-1\"?><package xmlns=\"http://www.idpf.org/2007/opf\"><metadata xmlns:dc=\"http://purl.org/dc/elements/1.1/\"><dc:title>Caf\xE9</dc:title></metadata></package>".b
      end
      expect(described_class.call(path).title).to eq("Café")
    end
  end

  describe "unreadable files" do
    it "rejects a file that is not a zip and a truncated zip" do
      junk = dir.join("junk.epub").tap { _1.write("not a zip at all") }
      full = build_epub(dir.join("full.epub"), metadata: "<dc:title>T</dc:title>")
      truncated = dir.join("cut.epub").tap { _1.binwrite(File.binread(full)[0, 120]) }

      [ junk, truncated ].each do |path|
        expect { described_class.call(path) }.to raise_error(Extractors::UnreadableFile) { |e| expect(e.key).to eq(:not_an_epub) }
      end
    end

    it "rejects a package without a root element or without any OPF" do
      path = build_epub(dir.join("a.epub"), metadata: "", container: nil, opf_path: "OEBPS/notes.txt")
      expect { described_class.call(path) }.to raise_error(Extractors::UnreadableFile, /container/)
      bad = dir.join("b.epub")
      Zip::OutputStream.open(bad.to_s) do |zip|
        zip.put_next_entry("META-INF/container.xml")
        zip.write EpubBuilder::CONTAINER
        zip.put_next_entry("OEBPS/content.opf")
        zip.write "<html/>"
      end
      expect { described_class.call(bad) }.to raise_error(Extractors::UnreadableFile) { |e| expect(e.key).to eq(:invalid_package) }
    end

    it "refuses entries escaping the archive" do
      path = build_epub(dir.join("evil.epub"), metadata: "", entries: { "../evil.txt" => "x" })
      expect { described_class.call(path) }.to raise_error(Extractors::UnreadableFile) { |e| expect(e.key).to eq(:unsafe_entry) }
    end

    it "caps the size read from the package" do
      stub_const("Extractors::Epub::MAX_TEXT_BYTES", 50)
      path = build_epub(dir.join("big.epub"), metadata: "<dc:title>#{'x' * 200}</dc:title>")
      expect { described_class.call(path) }.to raise_error(Extractors::UnreadableFile) { |e| expect(e.key).to eq(:entry_too_large) }
    end

    def encryption(algorithm, uri)
      <<~XML
        <encryption xmlns="urn:oasis:names:tc:opendocument:xmlns:container" xmlns:enc="http://www.w3.org/2001/04/xmlenc#">
          <enc:EncryptedData><enc:EncryptionMethod Algorithm="#{algorithm}"/><enc:CipherData><enc:CipherReference URI="#{uri}"/></enc:CipherData></enc:EncryptedData>
        </encryption>
      XML
    end

    it "raises DrmProtected when content documents are encrypted" do
      path = build_epub(dir.join("drm.epub"), metadata: "<dc:title>T</dc:title>",
                        entries: { "META-INF/encryption.xml" => encryption("http://www.w3.org/2001/04/xmlenc#aes128-cbc", "OEBPS/ch1.xhtml") })
      expect { described_class.call(path) }.to raise_error(Extractors::DrmProtected)
    end

    it "accepts font obfuscation" do
      path = build_epub(dir.join("fonts.epub"), metadata: "<dc:title>Fonts</dc:title>",
                        entries: { "META-INF/encryption.xml" => encryption("http://www.idpf.org/2008/embedding", "OEBPS/f.otf") })
      expect(described_class.call(path).title).to eq("Fonts")
    end
  end

  it "works on the sample generator EPUBs" do
    path = Snugread::SampleBooks.epub(dir.join("gen.epub"), title: "The Gate of Vale", author: "Bastien Roy", series: "Chronicles of Vale", position: 1)
    expect(described_class.call(path)).to have_attributes(
      title: "The Gate of Vale", series: "Chronicles of Vale", series_position: 1, language: "en", publisher: "Snugread Sample Press"
    ).and(have_attributes(cover: a_hash_including(content_type: "image/jpeg")))
  end
end
