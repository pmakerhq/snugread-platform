require "rails_helper"

# Shared by CBZ and CBR: the archive format is the only difference.
RSpec.shared_examples "a comic extractor" do |format|
  let(:dir) { Pathname(Dir.mktmpdir) }
  let(:path) { dir.join("comic.#{format}") }

  after { FileUtils.remove_entry(dir) }

  def build(**options) = public_send("build_#{described_class.name.demodulize.downcase}", path, **options)
  def extract(body = nil, **options) = described_class.call(build(info: body && comic_info(body), **options))

  matcher :raise_unreadable do |key|
    supports_block_expectations
    match do |block|
      block.call
      false
    rescue Extractors::UnreadableFile => e
      e.key == key
    end
  end

  let(:full_info) do
    <<~XML
      <Title>The Beginning</Title><Series>Tiny Heroes</Series><Number>001</Number><Volume>9</Volume>
      <Summary>First &amp; best.</Summary><Year>2020</Year><Month>3</Month><Day>15</Day>
      <Writer>Ada Marlowe, Bastien Roy</Writer><Penciller>Chiara Bellini</Penciller><Inker>Dmitri Volkov</Inker>
      <Colorist>Elsie Thornton</Colorist><Letterer>Farid Haddad</Letterer><CoverArtist>Ada Marlowe</CoverArtist><Editor>Bastien Roy</Editor>
      <Publisher>Hearth Press</Publisher><LanguageISO>fr-FR</LanguageISO><Genre>Adventure, Humor</Genre><Tags>humor, kids</Tags>
      <GTIN>9780306406157</GTIN><PageCount>99</PageCount>
    XML
  end

  it "maps ComicInfo.xml" do
    result = extract(full_info)

    expect(result).to have_attributes(
      title: "The Beginning", series: "Tiny Heroes", series_position: 1, description: "First & best.",
      published_on: Date.new(2020, 3, 15), publisher: "Hearth Press", language: "fr", isbn: "9780306406157",
      subjects: %w[Adventure Humor kids], page_count: 3
    )
    expect(result.authors).to eq(creators)
  end

  let(:creators) do
    [
      { name: "Ada Marlowe", sort_name: "Marlowe, Ada", role: "writer" },
      { name: "Bastien Roy", sort_name: "Roy, Bastien", role: "writer" },
      { name: "Chiara Bellini", sort_name: "Bellini, Chiara", role: "penciller" },
      { name: "Dmitri Volkov", sort_name: "Volkov, Dmitri", role: "inker" },
      { name: "Elsie Thornton", sort_name: "Thornton, Elsie", role: "colorist" },
      { name: "Farid Haddad", sort_name: "Haddad, Farid", role: "letterer" },
      { name: "Ada Marlowe", sort_name: "Marlowe, Ada", role: "cover_artist" },
      { name: "Bastien Roy", sort_name: "Roy, Bastien", role: "editor" }
    ]
  end

  it "builds the title from series and number, decimals included" do
    expect(extract("<Series>Tiny Heroes</Series><Number>1.5</Number>")).to have_attributes(title: "Tiny Heroes #1.5", series_position: BigDecimal("1.5"))
    expect(extract("<Series>Tiny Heroes</Series><Number>12</Number>").title).to eq("Tiny Heroes #12")
  end

  it "falls back to Volume when Number is absent, and to the series alone without a number" do
    expect(extract("<Series>Tiny Heroes</Series><Volume>3</Volume>")).to have_attributes(series_position: 3, title: "Tiny Heroes #3")
    expect(extract("<Series>Tiny Heroes</Series>")).to have_attributes(series_position: nil, title: "Tiny Heroes")
  end

  it "ignores an invalid GTIN and junk numbers" do
    expect(extract("<GTIN>123</GTIN><Number>one</Number>")).to have_attributes(isbn: nil, series_position: nil)
  end

  it "reads ComicInfo.xml case-insensitively, one level down, with a BOM" do
    result = extract(nil, entries: { "Issue/comicinfo.XML" => "\xEF\xBB\xBF".b + comic_info("<Series>Deep</Series>"), "Issue/page1.png" => comic_page(1) })
    expect(result.series).to eq("Deep")
  end

  it "uses the first page as cover and counts the images, not PageCount" do
    result = extract("<PageCount>99</PageCount>")
    expect(result.page_count).to eq(3)
    expect(result.cover).to include(filename: "page1.png", content_type: "image/png")
    expect(result.cover[:io].read).to eq(comic_page(1))
  end

  it "picks the FrontCover page, or the first page when the index is out of range" do
    pages = %(<Pages><Page Image="0"/><Page Image="2" Type="FrontCover"/></Pages>)
    expect(extract(pages).cover[:filename]).to eq("page3.png")
    expect(extract(%(<Pages><Page Image="42" Type="FrontCover"/></Pages>)).cover[:filename]).to eq("page1.png")
  end

  it "is ready without ComicInfo.xml" do
    expect(extract).to have_attributes(title: nil, authors: [], page_count: 3, cover: include(filename: "page1.png"))
  end

  it "ignores a malformed ComicInfo.xml but keeps pages and cover" do
    result = described_class.call(build(info: "<ComicInfo><Series>Oops</ComicInfo"))
    expect(result).to have_attributes(series: nil, page_count: 3, cover: include(filename: "page1.png"))
  end

  it "does not expand entities or fetch the network" do
    xml = %(<?xml version="1.0"?><!DOCTYPE c [<!ENTITY x SYSTEM "file:///etc/hostname">]><ComicInfo><Title>&x;</Title></ComicInfo>)
    expect(described_class.call(build(info: xml)).title).to be_blank
  end

  it "reads entry names containing glob characters and leading dashes" do
    result = described_class.call(build(entries: { "-a[1].png" => comic_page(7), "b.png" => comic_page(2) }))
    expect(result.cover[:io].read).to eq(comic_page(7))
  end

  it "does not take a non-image cover" do
    expect(described_class.call(build(entries: { "a.png" => "not an image" })).cover).to be_nil
  end

  it "fails an archive without images" do
    expect { described_class.call(build(entries: { "readme.txt" => "hi" })) }.to raise_unreadable(:archive_no_images)
  end

  it "fails a corrupt archive" do
    path.binwrite("junk" * 50)
    expect { described_class.call(path.to_s) }.to raise_unreadable(:archive_unreadable)
  end

  it "translates every error key in English and French" do
    keys = %i[archive_encrypted archive_multivolume archive_no_images archive_timeout archive_unreadable archive_tool_missing]
    keys.each { |key| expect(Extractors::UnreadableFile.new(key).translate(locale: :fr)).not_to include("translation missing") }
  end
end
