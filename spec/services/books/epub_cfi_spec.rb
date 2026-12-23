require "rails_helper"

RSpec.describe Books::EpubCfi do
  def before(body, cfi) = described_class.text_before(%(<?xml version="1.0"?><html xmlns="http://www.w3.org/1999/xhtml"><head><title>T</title></head><body>#{body}</body></html>), cfi)

  it "gives the text before the start of a range, or before a single place" do
    body = "<p>One two</p><p>Three four</p>"
    expect(before(body, "epubcfi(/6/4!/4,/4/1:6,/4/1:9)")).to eq("One two\nThree")
    expect(before(body, "epubcfi(/6/4!/4/4/1:0)")).to eq("One two")
    expect(before(body, "epubcfi(/6/4!/4/2/1:0)")).to eq("")
  end

  it "stops before an element, such as an image at the top of the page" do
    expect(before("<p>One</p><img alt='x'/><p>Two</p>", "epubcfi(/6/4!/4/4)")).to eq("One")
  end

  it "stops before a row or a cell of a table" do
    table = "<p>Zero</p><table><tbody><tr><td>One</td><td>Two</td></tr><tr><td>Three</td><td>Four</td></tr></tbody></table>"
    expect(before(table, "epubcfi(/6/4!/4/4/2/4)")).to eq("Zero\nOneTwo")
    expect(before(table, "epubcfi(/6/4!/4/4/2/2/4)")).to eq("Zero\nOne")
  end

  it "counts offsets in UTF-16 units, through comments, CDATA, named entities and ids with commas" do
    expect(before("<p>a🦊b<!-- c -->de</p>", "epubcfi(/6/4!/4/2/1:5)")).to eq("a🦊bd")
    expect(before("<p>caf&eacute; &amp; tea</p>", "epubcfi(/6/4!/4/2/1:6)")).to eq("café &")
    expect(before("<p>One</p><p>Two</p>", "epubcfi(/6/4!/4[b^],y],/4[p,2]/1:1,/4[p,2]/1:2)")).to eq("One\nT")
  end

  # The browser shows CDATA, the stored text leaves it out: the two then differ and Books::ReadText drops the section.
  it "keeps the place after a CDATA block" do
    expect(before("<p>a<![CDATA[bc]]>de</p>", "epubcfi(/6/4!/4/2/1:4)")).to end_with("d")
  end

  it "is nil when the place cannot be found for sure" do
    [ nil, "", "nonsense", "epubcfi(/6/4)", "epubcfi(/6/4!)", "epubcfi(/6/4!/4/9/1:0)", "epubcfi(/6/4!/4/2/1:99)", "epubcfi(/6/4!/4/2/3:0)" ].each do |cfi|
      expect(before("<p>One</p>", cfi)).to be_nil, cfi.inspect
    end
    expect(described_class.text_before(nil, "epubcfi(/6/4!/4/2/1:0)")).to be_nil
    expect(before("<p>One<br></p>", "epubcfi(/6/4!/4/2/1:1)")).to be_nil
  end
end
