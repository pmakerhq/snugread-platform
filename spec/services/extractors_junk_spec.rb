require "rails_helper"

RSpec.describe Extractors do
  describe ".junk_author?" do
    junk = [ "CBZ and CBR to PDF Converter", "calibre (5.37.0) [https://calibre-ebook.com]", "Adobe Acrobat Pro DC", "Acrobat PDFMaker 21 for Word",
             "iLovePDF", "PDFium", "GPL Ghostscript 9.50", "pdfTeX-1.40.21", "Mac OS X 10.15 Quartz PDFContext", "LibreOffice 7.1",
             "Microsoft® Word 2016", "Microsoft Office Word", "PDF Creator", "PDFCreator Free", "Nitro PDF generator", "Unknown", "anonymous",
             "Administrator", "admin", "User", "owner", "(null)", "report.doc" ]
    real = [ "René Goscinny", "René Goscinny, Albert Uderzo", "Didier Conrad", "Jane Austen", "Adobe Creative Team", "Victor Hugo",
             "Emmanuel Guibert", "Marc Boutavant", "Jean-Yves Ferri" ]

    junk.each { |name| it("rejects #{name.inspect}") { expect(described_class.junk_author?(name)).to be true } }
    real.each { |name| it("keeps #{name.inspect}") { expect(described_class.junk_author?(name)).to be false } }

    it "rejects the tool that wrote the file and the file name" do
      expect(described_class.junk_author?("Scan Studio", software: [ "scan studio" ])).to be true
      expect(described_class.junk_author?("asterix 36", filename: "BD/Asterix 36.pdf")).to be true
    end
  end

  describe ".junk_title?" do
    [ "untitled", "Sans titre", "Microsoft Word - these.docx", "scan.pdf", "Unknown" ].each do |title|
      it("rejects #{title.inspect}") { expect(described_class.junk_title?(title)).to be true }
    end

    [ "Astérix - Le Papyrus de César - n°36", "The Creator", "Adobe Photoshop Classroom in a Book", "Emma" ].each do |title|
      it("keeps #{title.inspect}") { expect(described_class.junk_title?(title)).to be false }
    end

    it "rejects the file name and the tool that wrote the file" do
      expect(described_class.junk_title?("Asterix 36.PDF", filename: "BD/Asterix 36.pdf")).to be true
      expect(described_class.junk_title?("Asterix 36", filename: "BD/asterix 36.pdf")).to be false
      expect(described_class.junk_title?("ImageConverter", software: [ "ImageConverter" ])).to be true
    end
  end

  it "drops junk title and authors from a result" do
    result = Extractors::Result.new(title: "iLovePDF", software: [ "iLovePDF" ],
      authors: [ { name: "CBZ and CBR to PDF Converter", role: "author" }, { name: "René Goscinny", role: "author" } ])
    expect(result.without_junk(filename: "a.pdf")).to have_attributes(title: nil, authors: [ { name: "René Goscinny", role: "author" } ])
  end
end
