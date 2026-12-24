require "rails_helper"

# rubocop:disable RSpec/EmptyExampleGroup -- it_suggests defines the examples
RSpec.describe Tonight, :library_roots do
  subject(:suggestion) { described_class.new(user).suggestion }

  let(:user) { create(:user) }
  let(:library) { create(:library) }
  let(:series) { Series.create!(name: "Sherlock Holmes") }

  before { travel_to(Time.zone.local(2026, 3, 10, 21)) }

  # 100 minutes at the average pace unless told otherwise.
  def book(title, **attributes) = create(:book, library:, status: "ready", title:, word_count: 25_000, **attributes)
  def volume(position, **) = book("Volume #{position}", series:, series_position: position, **)
  def read(book, ago: 2.days, source: :automatic, by: user) = create(:read_status, user: by, book:, source:, status: :read).update_columns(finished_at: ago.ago, updated_at: ago.ago)

  def start(book, percentage, ago: 2.days, by: user)
    create(:reading_progress, user: by, book:, percentage:)
    by.reading_progresses.find_by(book:).update_columns(updated_at: ago.ago)
    by.read_statuses.find_by(book:)&.update_columns(updated_at: ago.ago)
  end

  def refuse(book) = TonightRefusal.refuse!(user:, book:)

  def self.it_suggests(title, reason)
    it "suggests #{title}: #{reason}" do
      expect([ suggestion.book.title, suggestion.reason.to_s ]).to eq([ title, reason ])
    end
  end

  context "without any book" do
    it { is_expected.to be_nil }
  end

  context "with no history" do
    before do
      book("Newest", created_at: 3.days.ago)
      book("Older", created_at: 4.days.ago)
      volume(7)
    end

    it_suggests "Newest", "Added 3 days ago. You haven't opened it yet."
  end

  context "when only the middle of a series is left" do
    before { volume(7, created_at: 3.days.ago) }

    it_suggests "Volume 7", "Added 3 days ago. You haven't opened it yet."
  end

  context "with a book being read" do
    before do
      start(book("Current"), 0.35)
      start(book("Before"), 0.2, ago: 5.days)
      book("Unread")
    end

    it_suggests "Current", "You're 35% in. You last read it 2 days ago."

    it "goes by the day a book was read, not by the day its position arrived" do
      before = Book.find_by!(title: "Before")
      ReadingProgress.save_for!(user:, book: before, locator: user.reading_progresses.find_by!(book: before).locator, percentage: 0.3, read_at: 4.days.ago)
      expect(suggestion.book.title).to eq("Current")
    end
  end

  context "with a book almost finished" do
    before { start(book("Current"), 0.9) }

    it_suggests "Current", "About 10 minutes left at an average pace."

    it "uses the measured pace and says so" do
      create(:reading_session, user:, book: Book.first, progress_delta: 0.2, started_at: 3.days.ago, ended_at: 3.days.ago + 40.minutes)

      expect(suggestion.reason.to_s).to eq("About 20 minutes left at your pace.")
    end
  end

  context "with a book just opened" do
    before { start(book("Current"), 0.004) }

    it_suggests "Current", "You opened it 2 days ago."
  end

  context "with a book marked as being read, without a position" do
    before { create(:read_status, user:, book: book("Current"), status: :reading) }

    it_suggests "Current", "It's marked “Reading”."
  end

  context "with a finished volume" do
    before do
      start(book("Current"), 0.35, ago: 5.days)
      volume(3)
      volume(2)
      read(volume(1))
    end

    it_suggests "Volume 2", "Next in Sherlock Holmes. You finished Volume 1 2 days ago."

    it "claims no date for a volume marked by hand" do
      user.read_statuses.read.update_all(source: :manual)

      expect(suggestion.reason.to_s).to eq("Next in Sherlock Holmes, after Volume 1, which you've read.")
    end

    it "prefers the book read since" do
      user.reading_progresses.update_all(updated_at: 1.day.ago)

      expect(suggestion.book.title).to eq("Current")
    end

    it "does not skip a volume that cannot be read" do
      Book.find_by(title: "Volume 2").update_columns(status: "failed")

      expect(suggestion.book.title).to eq("Current")
    end

    it "does not offer another copy of a volume already read" do
      read(book("Volume 2, PDF", series:, series_position: 2, format: "pdf"), ago: 3.days)

      expect(suggestion.book.title).to eq("Volume 3")
    end
  end

  context "with a reading list" do
    before do
      list = create(:reading_list, user:, name: "Club")
      books = [ book("First"), book("Second"), book("Third") ]
      books.each { list.add(_1) }
      read(books.first)
      create(:read_status, user:, book: book("Planned"))
    end

    it_suggests "Second", "The first book you haven't finished in your list “Club”."

    it "has nothing else to say of the list once refused" do
      refuse(Book.find_by(title: "Second"))

      expect([ suggestion.book.title, suggestion.reason.to_s ]).to eq([ "Planned", "You marked it “To read”." ])
    end
  end

  context "with a book left long ago" do
    before do
      start(book("Left"), 0.35, ago: 8.months)
      book("Unread")
    end

    it_suggests "Left", "You're 35% in."

    it "comes after what the user planned" do
      create(:read_status, user:, book: Book.find_by(title: "Unread"))

      expect(suggestion.book.title).to eq("Unread")
    end
  end

  context "when every book is read" do
    before do
      read(book("Recent"))
      read(book("Long ago"), ago: 2.years)
    end

    it_suggests "Long ago", "You finished it about 2 years ago. Read it again?"
  end

  context "with books refused today" do
    before { 2.times { |n| book("Book #{n}", created_at: n.days.ago) } }

    it "moves on, then has nothing left, then starts again tomorrow" do
      refuse(described_class.new(user).suggestion.book)
      expect(described_class.new(user).suggestion.book.title).to eq("Book 1")

      refuse(Book.find_by(title: "Book 1"))
      expect(described_class.new(user)).to have_attributes(suggestion: nil, refused?: true)

      travel(2.days)
      expect(described_class.new(user).suggestion.book.title).to eq("Book 0")
    end

    it "changes nothing for another user" do
      refuse(Book.find_by(title: "Book 0"))

      expect(described_class.new(create(:user)).suggestion.book.title).to eq("Book 0")
    end
  end

  it "never suggests a removed, missing, failed or unanalysed book, whatever the reason" do
    [ { removed_at: Time.current }, { status: "missing" }, { status: "failed" }, { status: "pending" } ].each do |state|
      gone = [ book("Current"), book("Planned"), book("Untouched"), book("Finished") ]
      start(gone[0], 0.5)
      create(:read_status, user:, book: gone[1])
      read(gone[3])
      gone.each { _1.update_columns(state) }
    end

    expect(suggestion).to be_nil
    expect(described_class.new(user).fits(60)).to be_empty
  end

  it "says nothing of other users' reading" do
    other = create(:user)
    start(book("Theirs"), 0.5, by: other)
    read(volume(1), by: other)
    create(:reading_list, user: other, name: "Secret").add(Book.first)
    book("New", created_at: 1.minute.from_now)

    expect(suggestion.reason.code).to eq(:newest)
  end
end
# rubocop:enable RSpec/EmptyExampleGroup
