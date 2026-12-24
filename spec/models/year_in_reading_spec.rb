require "rails_helper"

RSpec.describe YearInReading do
  let(:user) { create(:user) }
  let(:emma) { create(:book, title: "Emma") }
  let(:persuasion) { create(:book, title: "Persuasion") }
  let(:zone) { ActiveSupport::TimeZone["Paris"] }

  around { |example| travel_to(zone.local(2026, 12, 24, 12)) { example.run } }

  def session(at, minutes: 30, book: emma, **attributes)
    create(:reading_session, user: user, book: book, started_at: at, ended_at: at + minutes.minutes, **attributes)
  end

  def year(number = 2026, zone: self.zone) = described_class.new(user: user, year: number, zone: zone)

  it "gives the figures of the statistics page for the same days" do
    session(zone.local(2026, 1, 1, 0, 10), pages_read: 12, finished: true)
    session(zone.local(2026, 7, 14, 22), minutes: 95, book: persuasion)
    session(zone.local(2025, 12, 31, 20), book: persuasion, finished: true)
    stats = ReadingStats.new(user: user, period: "year", zone: zone) # in December: since January 1

    expect(year).to have_attributes(seconds: stats.seconds, books_finished: stats.books_finished, books_count: stats.books_count, pages: stats.pages, buckets: stats.buckets)
    expect(year).to have_attributes(seconds: 125 * 60, books_finished: 1, books_count: 2)
  end

  it "cuts the year at midnight in the reader's time zone" do
    session(Time.utc(2025, 12, 31, 23, 30)) # 00:30 on January 1 in Paris

    expect(year(2026)).not_to be_empty
    expect(year(2025)).to be_empty
    expect(year(2025, zone: ActiveSupport::TimeZone["UTC"])).not_to be_empty
    expect(described_class.years(user: user, zone: zone)).to eq([ 2026 ])
    expect(described_class.years(user: user, zone: ActiveSupport::TimeZone["UTC"])).to eq([ 2025 ])
  end

  it "keeps a session that runs past midnight in the year it started" do
    session(zone.local(2025, 12, 31, 23, 30), minutes: 90)

    expect(year(2025).seconds).to eq(90 * 60)
    expect(year(2025).longest_evening).to have_attributes(date: Date.new(2025, 12, 31), seconds: 90 * 60)
    expect(year(2026)).to be_empty
  end

  it "lists the years with reading or marked books of this user, latest first" do
    session(zone.local(2023, 5, 1, 12))
    create(:read_status, user: user, book: persuasion, status: :read, finished_at: zone.local(2025, 3, 1))
    create(:reading_session, started_at: zone.local(2024, 5, 1), ended_at: zone.local(2024, 5, 1, 1))

    expect(described_class.years(user: user, zone: zone)).to eq([ 2025, 2023 ])
  end

  it "shelves a book finished twice once, in the year of the first time, in reading order" do
    session(zone.local(2026, 9, 1, 12), book: persuasion, finished: true)
    session(zone.local(2026, 3, 1, 12), finished: true)
    session(zone.local(2026, 10, 1, 12), finished: true)

    expect(year.finished.map { |finish| [ finish.book, finish.date ] }).to eq([ [ emma, Date.new(2026, 3, 1) ], [ persuasion, Date.new(2026, 9, 1) ] ])
    expect(year.also_read).to be_empty
  end

  it "keeps books only marked as read apart from the figures" do
    session(zone.local(2026, 3, 1, 12))
    create(:read_status, user: user, book: emma, status: :read, finished_at: zone.local(2026, 3, 2))
    session(zone.local(2025, 3, 1, 12), book: persuasion, finished: true)
    create(:read_status, user: user, book: persuasion, status: :read, finished_at: zone.local(2026, 3, 2))

    expect(year).to have_attributes(books_finished: 0, books_count: 1, marked_count: 1, marked: [ emma ], also_read: [])
  end

  it "lists the books read and not finished, most time first, twelve at most" do
    session(zone.local(2026, 3, 1, 12), minutes: 90)
    session(zone.local(2026, 3, 2, 12), book: persuasion, finished: true)
    14.times { |index| session(zone.local(2026, 4, 1, 12), minutes: index + 1, book: create(:book, title: "Book #{index}")) }

    expect(year.also_read_count).to eq(15)
    expect(year.also_read.map(&:title)).to eq([ "Emma", *(3..13).map { "Book #{it}" }.reverse ])
  end

  it "shows a year known only by marked books, the latest twelve of them" do
    14.times { |index| create(:read_status, user: user, status: :read, finished_at: zone.local(2020, 1, index + 1), book: create(:book, title: "Book #{index}")) }

    expect(year(2020)).to have_attributes(empty?: false, seconds: 0, marked_count: 14, longest_evening: nil, authors: [])
    expect(year(2020).marked.map(&:title)).to eq((2..13).map { "Book #{it}" }.reverse)
  end

  describe "#longest_evening" do
    it "adds up the reading from 18:00 to 05:00, past midnight included" do
      session(zone.local(2026, 6, 1, 17, 30), minutes: 60)                    # 30 min after 18:00
      session(zone.local(2026, 6, 2, 0, 30), minutes: 45, book: persuasion)
      session(zone.local(2026, 6, 2, 21), minutes: 60)
      session(zone.local(2026, 6, 3, 9), minutes: 300)                        # a morning

      expect(year.longest_evening).to have_attributes(date: Date.new(2026, 6, 1), seconds: 75 * 60, books: [ persuasion, emma ])
    end

    it "is nil without a real evening, or for the small hours of January 1" do
      session(zone.local(2026, 1, 1, 0, 30), minutes: 60)
      session(zone.local(2026, 6, 1, 21), minutes: 5)

      expect(year.longest_evening).to be_nil
    end
  end

  it "ranks the authors by time, without translators" do
    jane = Author.for_name("Jane Austen")
    emma.book_authors.create!(author: jane, role: "author")
    persuasion.book_authors.create!(author: jane, role: "author")
    persuasion.book_authors.create!(author: Author.for_name("A Translator"), role: "translator")
    ghosts = create(:book, title: "Ghosts").tap { it.book_authors.create!(author: Author.for_name("Edith Wharton"), role: "author") }
    session(zone.local(2026, 3, 1, 12), minutes: 20)
    session(zone.local(2026, 3, 2, 12), minutes: 25, book: persuasion)
    session(zone.local(2026, 3, 3, 12), minutes: 40, book: ghosts)
    session(zone.local(2025, 3, 3, 12), minutes: 400, book: ghosts)

    expect(year.authors.map { |author| [ author.name, author.seconds ] }).to eq([ [ "Jane Austen", 45 * 60 ], [ "Edith Wharton", 40 * 60 ] ])
  end

  it "still counts a book in the trash, and forgets one deleted for good" do
    session(zone.local(2026, 3, 1, 12), finished: true)
    emma.update_columns(removed_at: Time.current)
    expect(year.finished.map(&:book)).to eq([ emma ])

    emma.destroy!
    expect(year).to be_empty
  end
end
