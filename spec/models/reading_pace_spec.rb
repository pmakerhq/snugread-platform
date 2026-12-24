require "rails_helper"

RSpec.describe ReadingPace, :library_roots do
  subject(:pace) { described_class.new(user) }

  let(:user) { create(:user) }
  # 100 minutes at the average pace.
  let(:novel) { create(:book, status: "ready", word_count: 25_000) }
  let(:comic) { create(:book, status: "ready", format: "cbz", page_count: 40) }

  # Reads `share` of the book in `minutes`.
  def read(book, share, minutes, **) = create(:reading_session, user:, book:, progress_delta: share, started_at: 5.hours.ago, ended_at: 5.hours.ago + minutes.minutes, **)

  it "is the average until 20 minutes were read" do
    read(novel, 0.1, 19)

    expect(pace).not_to be_measured(novel)
    expect(pace.minutes(novel, 0.5)).to eq(50)
  end

  it "is the time spent over the average time of what was read, rounded up" do
    read(novel, 0.2, 30)
    read(novel, 0.1, 15)

    expect(pace).to be_measured(novel)
    expect(pace.minutes(novel)).to eq(150)
    expect(pace.minutes(novel, 0.101)).to eq(16)
  end

  it "keeps text and comics apart" do
    read(novel, 0.2, 40)

    expect(pace).not_to be_measured(comic)
    expect(pace.minutes(comic)).to eq(10)
  end

  it "ignores skimmed pages, a book left open and time without progress" do
    read(novel, 0.2, 20)
    read(novel, 0.2, 1)
    read(novel, 0.01, 60)
    read(novel, 0, 60)

    expect(pace.minutes(novel)).to eq(100)
  end

  it "ignores other readers" do
    read(novel, 0.1, 40, user: create(:user))

    expect(pace).not_to be_measured(novel)
  end

  it "says nothing of a book of unknown length" do
    expect(pace.minutes(create(:book))).to be_nil
  end
end
