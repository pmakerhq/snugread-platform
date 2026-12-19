require "rails_helper"

RSpec.describe ReadingSessions::Recorder do
  let(:user) { create(:user) }
  let(:now) { Time.zone.local(2026, 6, 1, 12, 0) }
  let(:book) { create(:book, format: "epub", page_count: 300) }

  def record(book: self.book, to:, from: nil, at: now, to_locator: {}, from_locator: nil)
    described_class.record(user: user, book: book, percentage: to, locator: to_locator, previous_percentage: from,
      previous_locator: from_locator, device_name: "Firefox on Linux", now: at)
  end

  it "starts a one-minute session on the first write" do
    session = record(from: 0.0, to: 0.01)

    expect(session).to have_attributes(started_at: now - 1.minute, ended_at: now, progress_delta: 0.01, device_name: "Firefox on Linux")
  end

  it "extends the session when the last one ended less than 10 minutes ago" do
    record(from: 0.0, to: 0.01)
    record(from: 0.01, to: 0.03, at: now + 9.minutes)

    expect(user.reading_sessions.sole).to have_attributes(started_at: now - 1.minute, ended_at: now + 9.minutes, progress_delta: 0.03)
  end

  it "starts a new session after the gap" do
    record(from: 0.0, to: 0.01)
    record(from: 0.01, to: 0.02, at: now + 11.minutes)

    expect(user.reading_sessions.count).to eq(2)
  end

  it "flags the session of a book resumed past 20% that reaches 98% by small steps" do
    first = record(from: 0.5, to: 0.6)
    last = record(from: 0.96, to: 0.99, at: now + 15.minutes)

    expect(first.reload.finished).to be(false)
    expect(last).to have_attributes(finished: true, progress_delta: 0.03)
  end

  it "flags the session when a large jump reaches the end, without counting it as reading" do
    session = record(from: 0.1, to: 1.0)

    expect(session).to have_attributes(finished: true, progress_delta: 0)
  end

  it "flags only the first time the book is finished" do
    record(from: 0.97, to: 0.99)
    again = record(from: 0.99, to: 1.0, at: now + 15.minutes)

    expect(again.finished).to be(false)
  end

  it "ignores a jump above 0.2 but still extends the time" do
    record(from: 0.0, to: 0.01)
    session = record(from: 0.01, to: 0.6, at: now + 2.minutes)

    expect(session).to have_attributes(progress_delta: 0.01, ended_at: now + 2.minutes)
    expect(user.reading_sessions.count).to eq(1)
  end

  it "records no progress for a backward move" do
    expect(record(from: 0.5, to: 0.3).progress_delta).to eq(0)
  end

  it "counts the first write only when it starts under 0.2" do
    expect(record(to: 0.05).progress_delta).to eq(0.05)
    expect(record(book: create(:book), to: 0.5).progress_delta).to eq(0)
  end

  describe "pages" do
    it "derives reflowable pages from the session's progress and the page count" do
      record(from: 0.0, to: 0.004)
      expect(record(from: 0.004, to: 0.01, at: now + 1.minute).pages_read).to eq(3)
    end

    it "is 0 without a page count" do
      expect(record(book: create(:book, page_count: nil), from: 0.0, to: 0.1).pages_read).to eq(0)
    end

    %w[ pdf cbz ].each do |format|
      it "uses the position difference for #{format}" do
        paged = create(:book, format: format, relative_path: "b.#{format}")
        session = record(book: paged, from: 0.1, to: 0.12, from_locator: { "locations" => { "position" => 10 } },
          to_locator: { "locations" => { "position" => 14 } })

        expect(session.pages_read).to eq(4)
      end
    end

    it "gives no negative pages for a backward move" do
      paged = create(:book, format: "pdf", relative_path: "b.pdf")
      session = record(book: paged, from: 0.5, to: 0.4, from_locator: { "locations" => { "position" => 50 } },
        to_locator: { "locations" => { "position" => 40 } })

      expect(session.pages_read).to eq(0)
    end

    it "is 0 when a position is missing" do
      paged = create(:book, format: "cbz", relative_path: "b.cbz")
      expect(record(book: paged, from: 0.1, to: 0.12, to_locator: { "locations" => { "position" => 4 } }).pages_read).to eq(0)
    end
  end
end
