require "rails_helper"

RSpec.describe Tonight::Fits, :library_roots do
  let(:user) { create(:user) }
  let(:library) { create(:library) }

  # 1,000 minutes at the average pace.
  let(:novel) { book("Novel", word_count: 250_000) }

  def book(title, **) = create(:book, library:, status: "ready", title:, **)
  def comic(title, pages, **) = book(title, format: "cbz", page_count: pages, **)

  def start(book, percentage, href: "ch1.xhtml") = create(:reading_progress, user:, book:, percentage:, locator: { "href" => href, "locations" => { "totalProgression" => percentage } })

  # sizes: share of the book by section, title nil for a section the table of contents does not name.
  def sections(book, *sizes, characters: nil)
    rows = sizes.each_with_index.map do |(size, title), position|
      { position:, href: "ch#{position + 1}.xhtml", title:, size: (size * 1000).round, text_offset: 0, characters: characters ? characters[position] : (size * 1000).round }
    end
    BookSection.replace(book.id, rows)
  end

  def pace(factor, book: novel)
    share = 30.0 / book.estimated_reading_minutes
    create(:reading_session, user:, book:, progress_delta: share, started_at: 5.hours.ago, ended_at: 5.hours.ago + (30 * factor).minutes)
  end

  def fits(minutes) = Tonight.new(user).fits(minutes).map { [ _1.book.title, _1.to_s, _1.minutes ] }

  it "offers the end of the current chapter, then as many chapters as fit" do
    sections(novel, [ 0.02, "One" ], [ 0.02, "Two" ], [ 0.96, "Three" ])
    start(novel, 0.01)

    expect(fits(15)).to eq([ [ "Novel", "To the end of your chapter", 10 ] ])
    expect(fits(45)).to eq([ [ "Novel", "2 chapters, yours included", 30 ] ])
  end

  it "joins the sections the table of contents does not name to their chapter" do
    sections(novel, [ 0.02, "One" ], [ 0.02, nil ], [ 0.96, "Two" ])
    start(novel, 0.01)

    expect(fits(45)).to eq([ [ "Novel", "To the end of your chapter", 30 ] ])
  end

  it "follows the measured pace" do
    sections(novel, [ 0.02, "One" ], [ 0.98, "Two" ])
    start(novel, 0.01)
    pace(2)

    expect(fits(25)).to eq([ [ "Novel", "To the end of your chapter", 20 ] ])
    expect(Tonight.new(user).fits(25).first.measured).to be(true)
    expect(fits(15)).to eq([ [ "Novel", "About 7 pages", 15 ] ])
  end

  it "trusts the longer of bytes and characters" do
    sections(novel, [ 0.02, "One" ], [ 0.98, "Two" ], characters: [ 40, 960 ])
    start(novel, 0.0001)

    expect(fits(45)).to eq([ [ "Novel", "To the end of your chapter", 40 ] ])
  end

  it "does not count a chapter just finished" do
    sections(novel, [ 0.02, "One" ], [ 0.02, "Two" ], [ 0.96, "Three" ])
    start(novel, 0.0199)

    expect(fits(25)).to eq([ [ "Novel", "To the end of your chapter", 21 ] ])
  end

  it "gives pages when the chapter is too long, or unknown" do
    sections(novel, [ 0.5, "One" ], [ 0.5, "Two" ])
    start(novel, 0.01)
    expect(fits(15)).to eq([ [ "Novel", "About 15 pages", 15 ] ])

    user.reading_progresses.first.update!(locator: { "href" => "elsewhere.xhtml", "locations" => {} })
    expect(fits(15)).to eq([ [ "Novel", "About 15 pages", 15 ] ])
  end

  it "gives pages of a long PDF, which has no chapters" do
    pdf = book("Manual", format: "pdf", page_count: 300)
    start(pdf, 0.5, href: "publication.pdf")

    expect(fits(25)).to eq([ [ "Manual", "About 12 pages", 25 ] ])
  end

  it "offers the end of a book almost finished" do
    start(book("Novella", word_count: 75_000), 0.97)

    expect(fits(15)).to eq([ [ "Novella", "To the end of the book", 9 ] ])
    expect(fits(5)).to eq([ [ "Novella", "About 5 pages", 5 ] ])
  end

  it "offers the rest of a comic being read, and the next volume" do
    series = Series.create!(name: "Nemo")
    create(:read_status, user:, book: comic("Nemo 1", 40, series:, series_position: 1), status: :read)
    comic("Nemo 2", 60, series:, series_position: 2)
    start(comic("Other", 40), 0.5, href: "p20.jpg")

    expect(fits(15)).to contain_exactly([ "Other", "To the end of the book", 5 ], [ "Nemo 2", "The whole comic", 15 ])
    expect(fits(5)).to eq([ [ "Other", "To the end of the book", 5 ] ])
  end

  it "does not put pages of a next volume before what really stops somewhere" do
    series = Series.create!(name: "Holmes")
    create(:read_status, user:, book: book("One", series:, series_position: 1), status: :read)
    book("Two", series:, series_position: 2, word_count: 100_000)
    expect(fits(25)).to eq([ [ "Two", "About 25 pages", 25 ] ])

    book("Story", word_count: 5_000)
    expect(fits(25)).to eq([ [ "Story", "The whole book", 20 ] ])
  end

  it "offers the longest short books, text and comics in turn, planned ones first" do
    book("Story", word_count: 5_000)
    book("Tale", word_count: 2_500)
    comic("Issue", 80)
    comic("Strip", 8)
    create(:read_status, user:, book: comic("Planned", 40))
    book("Too long", word_count: 7_500)

    expect(fits(25)).to eq([ [ "Planned", "The whole comic", 10 ], [ "Story", "The whole book", 20 ], [ "Issue", "The whole comic", 20 ] ])
  end

  it "applies the pace of each kind to short books" do
    book("Story", word_count: 5_000)
    comic("Issue", 80)
    pace(2)

    expect(fits(25)).to eq([ [ "Issue", "The whole comic", 20 ] ])
  end

  it "leaves out read, refused and later volumes, and books of unknown length" do
    create(:read_status, user:, book: comic("Read", 40), status: :read)
    TonightRefusal.refuse!(user:, book: comic("Refused", 40))
    comic("Volume 5", 40, series: Series.create!(name: "Nemo"), series_position: 5)
    book("Unknown")

    expect(fits(25)).to eq([])
  end

  it "falls back on pages of the suggestion for a new user with only long books" do
    novel

    expect(fits(15)).to eq([ [ "Novel", "About 15 pages", 15 ] ])
  end

  it "never answers with more than the time given" do
    sections(novel, *Array.new(100) { |n| [ 0.01, "Chapter #{n}" ] })
    start(novel, 0.123, href: "ch13.xhtml")
    [ 1_000, 3_000, 5_100, 9_000, 14_000 ].each { book("Text #{_1}", word_count: _1) }
    [ 10, 55, 99, 180, 300 ].each { comic("Comic #{_1}", _1) }
    pace(1.37)
    pace(0.71, book: comic("Long", 400))

    described_class::CHOICES.each do |minutes|
      expect(fits(minutes).map(&:last)).to have_attributes(size: 3).and all(be_between(1, minutes))
    end
  end
end
