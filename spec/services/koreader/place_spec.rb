require "rails_helper"

RSpec.describe Koreader::Place, :library_roots do
  let(:library) { create(:library) }

  describe "an EPUB" do
    let(:book) { koreader_epub(library) }

    def round_trip(xpointer, percentage = 0.5)
      locator, total = described_class.to_locator(book, xpointer, percentage)
      [ locator, described_class.from_locator(book, locator, total).first ]
    end

    it "reads an XPointer as a place of the web reader, and back" do
      locator, back = round_trip("/body/DocFragment[2]/body/div/p[1]/text().6")
      expect(locator).to include("href" => "OEBPS/c2.xhtml", "type" => "application/xhtml+xml")
      expect(locator["locations"]).to include("cfi" => "epubcfi(/6/4!/4/4/2/1:6)", "progression" => be_between(0, 0.3), "totalProgression" => be_between(0.2, 0.6))
      expect(back).to eq("/body/DocFragment[2]/body/div/p[1]/text()[1].6")
    end

    it "counts white space as CREngine does, collapsed" do
      locator, back = round_trip("/body/DocFragment[2]/body/div/p[2]/text()[1].6")
      expect(locator.dig("locations", "cfi")).to eq("epubcfi(/6/4!/4/4/4/1:8)")
      expect(back).to eq("/body/DocFragment[2]/body/div/p[2]/text()[1].6")
    end

    it "counts UTF-16 units in the CFI" do
      locator = described_class.to_locator(book, "/body/DocFragment[2]/body/div/p[2]/text()[3].19", 0.5).first
      expect(locator.dig("locations", "cfi")).to eq("epubcfi(/6/4!/4/4/4/5:20)")
    end

    # KOReader opens page 1 for an XPointer it does not find.
    it "falls back on the element before a text whose rank is not certain" do
      _, back = round_trip("/body/DocFragment[2]/body/div/p[2]/text()[3].19")
      expect(back).to eq("/body/DocFragment[2]/body/div/p[2]/i")
    end

    it "resolves the range of the web reader, and a fraction alone" do
      locator = { "href" => "OEBPS/c2.xhtml", "locations" => { "progression" => 0.2, "cfi" => "epubcfi(/6/4!/4/4,/2/1:6,/4/1:3)" } }
      expect(described_class.from_locator(book, locator, 0.4)).to eq([ "/body/DocFragment[2]/body/div/p[1]/text()[1].6", 0.4 ])
      expect(described_class.from_locator(book, { "locations" => { "totalProgression" => 0.99 } }, 0.99).first).to start_with("/body/DocFragment[3]/body/p[2]/")
    end

    it "keeps the percentage of a place it does not find in the book" do
      [ "/body/DocFragment[9]/body/p", "/body/DocFragment[#{"9" * 40}]", "12", "nonsense" ].each do |progress|
        expect(described_class.to_locator(book, progress, 0.42)).to eq([ { "locations" => { "totalProgression" => 0.42 } }, 0.42 ])
      end
    end

    it "goes as far as the pointer leads" do
      locator = described_class.to_locator(book, "/body/DocFragment[2]/body/div/section[4]/text()[#{"9" * 40}].1", 0.5).first
      expect(locator.dig("locations", "cfi")).to eq("epubcfi(/6/4!/4/4)")
    end

    it "marks the end as the end" do
      expect(described_class.to_locator(book, "/body/DocFragment[3]/body/p[1]/text().0", 1.0).last).to eq(1.0)
    end

    it "opens a chapter that is not well-formed at its start" do
      broken = koreader_epub(library, name: "broken.epub", chapters: [ "<p>One.</p>", "<p>Two<p>Three <b>bold</p>" ])
      locator, = described_class.to_locator(broken, "/body/DocFragment[2]/body/p[2]/text().2", 0.8)
      expect(locator["href"]).to eq("OEBPS/c2.xhtml")
      expect(described_class.from_locator(broken, locator, 0.8).first).to eq("/body/DocFragment[2]")
    end

    it "keeps the percentage when the file is gone" do
      book
      FileUtils.rm(book.absolute_path)
      expect(described_class.to_locator(book, "/body/DocFragment[2]/body", 0.4).last).to eq(0.4)
      expect(described_class.from_locator(book, { "locations" => {} }, 0.4)).to eq([ nil, 0.4 ])
    end
  end

  describe "a book with pages" do
    it "converts PDF pages both ways" do
      book = koreader_book(library, "a.pdf", page_count: 12)
      locator, percentage = described_class.to_locator(book, "5", 0.4166)
      expect(locator).to eq("href" => "publication.pdf", "type" => "application/pdf",
        "locations" => { "progression" => 0, "totalProgression" => 0.4166, "position" => 5, "fragments" => [ "page=5" ] })
      expect(described_class.from_locator(book, locator, percentage)).to eq([ "5", 5.fdiv(12) ])
      expect(described_class.to_locator(book, "12", 1).last).to eq(1)
      expect(described_class.to_locator(book, "99", 1).first["locations"]["position"]).to eq(12)
    end

    it "converts comic pages both ways" do
      book = koreader_book(library, "a.cbz", page_count: 8)
      locator, percentage = described_class.to_locator(book, "4", 0.5)
      expect([ locator.dig("locations", "position"), percentage ]).to eq([ 4, 0.5 ])
      expect(described_class.from_locator(book, locator, 0.5)).to eq([ "4", 0.5 ])
    end

    it "finds the page of a percentage alone, whether or not the first page counts for zero" do
      book = koreader_book(library, "a.pdf", page_count: 300)
      pages = [ 150.fdiv(300), 149.fdiv(299), 1.0, 0 ].map { described_class.from_locator(book, { "locations" => { "totalProgression" => it } }, it).first.to_i }
      expect(pages).to match([ 150, be_within(1).of(150), 300, 1 ])
    end

    it "keeps the page of a book not counted yet" do
      book = koreader_book(library, "a.pdf", page_count: nil)
      expect(described_class.to_locator(book, "7", 0.1).first["locations"]).to include("position" => 7, "totalProgression" => 0.1)
    end

    it "keeps the percentage when the page is not a number" do
      expect(described_class.to_locator(koreader_book(library, "a.pdf", page_count: 12), "/body", 0.4).last).to eq(0.4)
    end
  end

  it "only reads the percentage of a MOBI book, and gives no place back" do
    book = koreader_book(library, "a.mobi")
    expect(described_class.to_locator(book, "/body/p[3]", 0.4)).to eq([ { "locations" => { "totalProgression" => 0.4 } }, 0.4 ])
    expect(described_class.from_locator(book, { "locations" => {} }, 0.4)).to eq([ nil, 0.4 ])
  end
end
