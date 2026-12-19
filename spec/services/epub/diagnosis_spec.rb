require "rails_helper"

RSpec.describe Epub::Diagnosis do
  let(:dir) { Pathname(Dir.mktmpdir("snugread-epub")) }
  let(:path) { sample_books.epub(dir.join("book.epub"), title: "Emma", author: "Jane Austen", text: EpubDefects::CAFE) }

  after { FileUtils.rm_rf(dir) }

  def codes = described_class.call(path).map(&:code)

  it "finds nothing in a valid EPUB" do
    expect(described_class.call(path)).to be_empty
  end

  describe "encoding_declaration" do
    it "flags text that is not UTF-8 and has no declaration" do
      break_encoding(path)

      issue = described_class.call(path).sole
      expect(issue).to have_attributes(code: "encoding_declaration", entry: "OEBPS/chapter3.xhtml")
    end

    it "flags a declaration without encoding, and a declared non-UTF-8 encoding" do
      rewrite_epub(path) do |package|
        package.replace("OEBPS/chapter1.xhtml", %(<?xml version="1.0"?><html xmlns="http://www.w3.org/1999/xhtml"><body><p>#{EpubDefects::CAFE}</p></body></html>))
        package.replace("OEBPS/chapter2.xhtml", %(<?xml version="1.0" encoding="iso-8859-1"?><html xmlns="http://www.w3.org/1999/xhtml"><body><p>plain</p></body></html>))
      end

      expect(described_class.call(path).map(&:entry)).to contain_exactly("OEBPS/chapter1.xhtml", "OEBPS/chapter2.xhtml")
    end

    it "flags a declaration that does not match the bytes" do
      rewrite_epub(path) { |package| package.replace("OEBPS/chapter1.xhtml", %(<?xml version="1.0" encoding="utf-8"?><p>#{EpubDefects::CAFE.encode('ISO-8859-1').b}</p>)) }

      expect(codes).to eq(%w[ encoding_declaration ])
    end

    it "accepts a lowercase utf-8 declaration, a BOM and plain ASCII without declaration" do
      rewrite_epub(path) do |package|
        package.replace("OEBPS/chapter1.xhtml", "\xEF\xBB\xBF<?xml version=\"1.0\" encoding=\"utf-8\"?><p>#{EpubDefects::CAFE}</p>".b)
        package.replace("OEBPS/chapter2.xhtml", "<html><body><p>ascii</p></body></html>")
      end

      expect(described_class.call(path)).to be_empty
    end
  end

  describe "broken_toc_link" do
    it "flags case mismatches, dead anchors and dead files in the NCX and the nav" do
      break_toc(path)

      issues = described_class.call(path).select { _1.code == "broken_toc_link" }
      expect(issues.map(&:entry).tally).to eq("OEBPS/toc.ncx" => 3, "OEBPS/nav.xhtml" => 1)
      expect(issues.map(&:detail)).to include(/Chapter1.xhtml.*chapter1.xhtml/, /nowhere/, /ghost.xhtml: no such file/)
    end

    it "does not flag percent-encoded links to a file with a space in its name" do
      rewrite_epub(path) { |package| package.replace("OEBPS/toc.ncx", package.read("OEBPS/toc.ncx").force_encoding("UTF-8").sub('src="chapter1.xhtml"', 'src="my%20chapter.xhtml"')) }
      Zip::File.open(path.to_s) { |zip| zip.get_output_stream("OEBPS/my chapter.xhtml") { _1.write("<html/>") } }

      expect(codes).to be_empty
    end

    it "keeps a link to a file that is in the archive but not in the manifest" do
      rewrite_epub(path) do |package|
        ncx = package.read("OEBPS/toc.ncx").force_encoding("UTF-8").sub('src="chapter1.xhtml"', 'src="extra.xhtml"')
        package.replace("OEBPS/toc.ncx", ncx)
      end
      Zip::File.open(path.to_s) { |zip| zip.get_output_stream("OEBPS/extra.xhtml") { _1.write("<html/>") } }

      expect(codes).to be_empty
    end
  end

  describe "missing_language" do
    it "flags an OPF without dc:language" do
      remove_language(path)

      expect(described_class.call(path)).to contain_exactly(have_attributes(code: "missing_language", entry: "OEBPS/content.opf"))
    end
  end

  it "raises on a file that is not an EPUB archive" do
    junk = dir.join("junk.epub").tap { _1.write("junk") }
    expect { described_class.call(junk) }.to raise_error(Epub::Package::Error)
  end
end
