require "rails_helper"

RSpec.describe ReadingStats do
  let(:user) { create(:user) }
  let(:book) { create(:book, title: "Emma") }
  let(:zone) { ActiveSupport::TimeZone["Paris"] }
  let(:now) { zone.local(2026, 6, 15, 12, 0) }

  around { |example| travel_to(now) { example.run } }

  def session(at:, minutes: 30, book: self.book, delta: 0.05, pages: 10, finished: false)
    create(:reading_session, user: user, book: book, started_at: at, ended_at: at + minutes.minutes, progress_delta: delta, pages_read: pages, finished: finished)
  end

  def stats(period = "month") = described_class.new(user: user, period: period, zone: zone)

  it "falls back to month for an unknown period" do
    expect(stats("decade").period).to eq("month")
  end

  it "totals time and pages of the period only" do
    session(at: now - 1.day)
    session(at: now - 2.days, minutes: 15, pages: 5)
    session(at: now - 40.days)

    expect(stats("month")).to have_attributes(seconds: 45 * 60, pages: 15)
    expect(stats("all")).to have_attributes(seconds: 75 * 60, pages: 25)
  end

  it "only counts the user's own sessions" do
    create(:reading_session, started_at: now - 1.day, ended_at: now - 1.day + 1.hour)
    expect(stats.seconds).to eq(0)
  end

  it "buckets a week per day, zero filled, in the zone" do
    session(at: zone.local(2026, 6, 15, 0, 30)) # 22:30 UTC the day before
    buckets = stats("week").buckets

    expect(buckets.size).to eq(7)
    expect(buckets.last).to have_attributes(date: Date.new(2026, 6, 15), seconds: 30 * 60)
    expect(buckets[-2].seconds).to eq(0)
  end

  it "keeps a winter evening on its day when read from summer" do
    session(at: zone.local(2025, 12, 31, 23, 30))
    expect(stats("year").buckets.find { it.seconds.positive? }.date).to eq(Date.new(2025, 12, 1))
  end

  it "buckets a year per month and a long history per year" do
    session(at: now - 1.month)
    expect(stats("year").buckets.size).to eq(12)
    expect(stats("year").granularity).to eq(:month)

    session(at: now - 5.years)
    expect(stats("all").granularity).to eq(:year)
    expect(stats("all").buckets.map(&:date).first).to eq(Date.new(2021, 1, 1))
  end

  it "counts a book in the period of the session that took it past 98%" do
    session(at: now - 60.days, delta: 0.3)
    session(at: now - 2.days, delta: 0.1, finished: true)
    session(at: now - 1.day, delta: 0.02)

    expect(stats("week").books_finished).to eq(1)
    expect(stats("all").books_finished).to eq(1)
  end

  it "does not count a book resumed past 20% on summed deltas" do
    session(at: now - 3.days, delta: 0.05)
    session(at: now - 1.day, delta: 0.05)

    expect(stats.books_finished).to eq(0)
  end

  it "keeps a book finished earlier out of a later period" do
    session(at: now - 60.days, delta: 0.1, finished: true)
    session(at: now - 1.day, delta: 0.1, finished: true)

    expect(stats("month").books_finished).to eq(0)
    expect(stats("all").books_finished).to eq(1)
  end

  describe "#streak" do
    it "counts consecutive days up to today" do
      [ 0, 1, 2, 4 ].each { |days| session(at: now - days.days) }
      expect(stats.streak).to eq(3)
    end

    it "stays alive while today is still empty" do
      [ 1, 2 ].each { |days| session(at: now - days.days) }
      expect(stats.streak).to eq(2)
    end

    it "is 0 after a missed day" do
      session(at: now - 2.days)
      expect(stats.streak).to eq(0)
    end
  end

  it "lists books by time read" do
    other = create(:book, title: "Persuasion")
    session(at: now - 1.day, minutes: 10)
    session(at: now - 1.day, minutes: 50, book: other)
    session(at: now - 2.days, minutes: 5)

    expect(stats.books.map { |b| [ b.title, b.seconds ] }).to eq([ [ "Persuasion", 3000 ], [ "Emma", 900 ] ])
  end
end
