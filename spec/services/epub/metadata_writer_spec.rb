require "rails_helper"

RSpec.describe Epub::MetadataWriter do
  let(:dir) { Pathname(Dir.mktmpdir("snugread-epub")) }
  let(:source) { sample_books.epub(dir.join("book.epub"), title: "Emma", author: "Jane Austen", series: "Old Series", position: 1) }
  let(:target) { dir.join("written.epub").to_s }
  let(:book) { create(:book, title: "Emma", sort_title: "Emma") }

  after { FileUtils.rm_rf(dir) }

  def write(book = self.book, **options) = described_class.call(source, target, book, **options)
  def entries(path) = Zip::File.open(path.to_s) { |zip| zip.entries.to_h { [ _1.name, _1.get_input_stream.read ] } }
  def opf(path = target) = entries(path).fetch("OEBPS/content.opf")
  def reread(path = target) = Extractors::Epub.call(path)

  def add_author(name, role: "author", sort_name: nil)
    book.book_authors.create!(author: Author.for_name(name, sort_name: sort_name), role: role, position: book.book_authors.size)
  end

  context "with an EPUB3 package" do
    it "writes every edited field and reads back through the extractor" do
      add_author("Ann Writer", sort_name: "Writer, Ann")
      add_author("Bob Translator", role: "trl")
      book.update!(title: "New Title", sort_title: "Title, New", language: "fr", publisher: "Edited <Press> & Co", published_on: Date.new(2020, 5, 17),
                   isbn: "9780306406157", description: "Line one & <b>two</b>\nLine three", series: Series.for_name("New Series"), series_position: 2.5,
                   locked_fields: %w[ title sort_title authors series series_position language publisher published_on isbn description tags ])
      book.tags = [ Tag.for_name("Classic"), Tag.for_name("Romance") ]

      write

      result = reread
      expect(result).to have_attributes(title: "New Title", language: "fr", publisher: "Edited <Press> & Co", published_on: Date.new(2020, 5, 17),
                                        isbn: "9780306406157", series: "New Series", series_position: 2.5, subjects: %w[ Classic Romance ])
      expect(result.description).to eq("Line one & two\nLine three") # the extractor reads descriptions as plain text
      expect(result.authors).to eq([ { name: "Ann Writer", sort_name: "Writer, Ann", role: "author" },
                                     { name: "Bob Translator", sort_name: SortName.person("Bob Translator"), role: "trl" } ])
      expect(described_class.pending(target, book)).to be_empty
      expect(opf).to include("Line one &amp; &lt;b&gt;two&lt;/b&gt;", 'property="file-as"', "Title, New")
    end

    it "leaves no dangling refines and never changes the unique identifier" do
      add_author("Ann Writer")
      book.update!(locked_fields: %w[ authors series ], series: nil)

      write

      doc = Nokogiri::XML(opf).remove_namespaces!
      ids = doc.xpath("//@id").map(&:value)
      expect(doc.xpath("//meta/@refines").map { _1.value.delete_prefix("#") } - ids).to be_empty
      expect(doc.xpath("//meta[@property='belongs-to-collection'] | //meta[starts-with(@name, 'calibre:series')]")).to be_empty
      expect(doc.at_xpath("//identifier[@id='uid']").text).to eq(Nokogiri::XML(opf(source)).remove_namespaces!.at_xpath("//identifier[@id='uid']").text)
    end

    it "updates dcterms:modified on every write" do
      book.update!(title: "Changed", locked_fields: %w[ title ])

      write

      expect(opf).to match(%r{<meta property="dcterms:modified">(?!2020-01-01)\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ</meta>})
      expect(reread.title).to eq("Changed")
    end

    it "clears the series, publisher and tags when the user emptied them" do
      book.update!(publisher: nil, series: nil, series_position: nil, locked_fields: %w[ publisher series series_position tags ])

      write

      expect(reread).to have_attributes(publisher: nil, series: nil, series_position: nil, subjects: [])
    end

    it "writes only the edited fields" do
      book.update!(title: "Changed", publisher: "Not locked", locked_fields: %w[ title ])

      write

      expect(reread).to have_attributes(title: "Changed", publisher: "Snugread Sample Press")
    end

    it "keeps the title-type refinement when replacing the title" do
      rewrite_epub(source) do |package|
        opf = package.read("OEBPS/content.opf").sub("<dc:title>Emma</dc:title>", '<dc:title id="t1">Emma</dc:title><meta refines="#t1" property="title-type">main</meta>')
        package.replace("OEBPS/content.opf", opf)
      end
      book.update!(title: "Changed", locked_fields: %w[ title ])

      write

      expect(opf).to include('refines="#t1"', ">Changed</dc:title>")
    end
  end

  context "with an EPUB2 package" do
    let(:source) do
      build_epub(dir.join("two.epub"), version: "2.0", metadata: <<~XML, manifest: '<item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/>')
        <dc:identifier id="uid">urn:uuid:1234</dc:identifier>
        <dc:title>Old</dc:title>
        <dc:creator opf:role="aut" opf:file-as="Old, Writer">Old Writer</dc:creator>
        <dc:contributor opf:role="bkp">Tool</dc:contributor>
        <dc:language>en</dc:language>
        <dc:date opf:event="publication">1999</dc:date>
        <meta name="calibre:series" content="Old Series"/>
        <meta name="calibre:series_index" content="3"/>
      XML
    end

    it "writes the legacy attributes and metas and keeps contributors" do
      add_author("New Writer", role: "edt", sort_name: "Writer, New")
      book.update!(title: "Newer", sort_title: "Newer, The", series: Series.for_name("Fresh"), series_position: 4, published_on: Date.new(2001, 2, 3),
                   locked_fields: %w[ title sort_title authors series series_position published_on ])

      described_class.call(source, target, book)

      xml = entries(target).fetch("OEBPS/content.opf")
      expect(xml).to include('opf:role="edt"', 'opf:file-as="Writer, New"', "Tool", 'name="calibre:title_sort" content="Newer, The"',
                             'name="calibre:series" content="Fresh"', 'name="calibre:series_index" content="4"')
      expect(xml).not_to include("belongs-to-collection", "dcterms:modified", "Old Writer", "Old Series")
      expect(reread(target)).to have_attributes(title: "Newer", series: "Fresh", series_position: 4, published_on: Date.new(2001, 2, 3))
      expect(reread(target).authors).to eq([ { name: "New Writer", sort_name: "Writer, New", role: "edt" } ])
      expect(described_class.pending(target, book)).to be_empty
    end
  end

  context "with a cover" do
    def png(width: 200, height: 300) = Vips::Image.black(width, height).new_from_image([ 10, 120, 200 ]).write_to_buffer(".png")

    it "replaces the cover at the same href, converted to the media type of the old one" do
      attach_cover_bytes(png)
      book.update!(locked_fields: %w[ cover ])

      write

      bytes = entries(target).fetch("OEBPS/cover.jpg")
      expect(Marcel::MimeType.for(StringIO.new(bytes))).to eq("image/jpeg")
      expect(Vips::Image.new_from_buffer(bytes, "").width).to eq(200)
      expect(described_class.pending(target, book)).to be_empty
    end

    it "adds a manifest item (and the cover meta in EPUB2) when the book had no cover image" do
      two = build_epub(dir.join("two.epub"), version: "2.0", metadata: "<dc:identifier id=\"uid\">x</dc:identifier><dc:title>T</dc:title>")
      attach_cover_bytes(png)
      book.update!(locked_fields: %w[ cover ])

      described_class.call(two, target, book)

      xml = entries(target).fetch("OEBPS/content.opf")
      expect(xml).to include('href="images/cover.jpg"', 'name="cover" content="cover-image"')
      expect(entries(target)).to include("OEBPS/images/cover.jpg")
      expect(reread(target).cover).to be_present
    end

    it "marks the new item as cover-image in EPUB3" do
      source3 = sample_books.epub(dir.join("nocover.epub"), title: "Emma", author: "Jane Austen", cover: false)
      attach_cover_bytes(png)
      book.update!(locked_fields: %w[ cover ])

      described_class.call(source3, target, book)

      expect(entries(target).fetch("OEBPS/content.opf")).to include('properties="cover-image"')
      expect(reread(target).cover[:content_type]).to eq("image/jpeg")
    end

    def attach_cover_bytes(bytes)
      book.cover.attach(io: StringIO.new(bytes), filename: "c.png", content_type: "image/png")
    end
  end

  describe "archive" do
    it "keeps mimetype first and stored, the other entries byte-identical and in order" do
      book.update!(title: "Changed", locked_fields: %w[ title ])

      write

      before = entries(source)
      after = entries(target)
      expect(after.keys).to eq(before.keys)
      expect(after.except("OEBPS/content.opf")).to eq(before.except("OEBPS/content.opf"))
      Zip::File.open(target) do |zip|
        expect(zip.entries.first).to have_attributes(name: "mimetype", compression_method: Zip::Entry::STORED)
      end
    end

    it "never touches the source" do
      bytes = File.binread(source)
      book.update!(title: "Changed", locked_fields: %w[ title ])

      write

      expect(File.binread(source)).to eq(bytes)
    end
  end
end
