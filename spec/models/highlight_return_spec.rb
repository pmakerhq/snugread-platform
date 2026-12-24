require "rails_helper"

# == Schema Information
#
# Table name: highlight_returns
#
#  id            :integer          not null, primary key
#  dismissed_at  :datetime
#  due_on        :date
#  interval_days :integer          default(0), not null
#  shown_on      :date             not null
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#  annotation_id :integer          not null
#
# Indexes
#
#  index_highlight_returns_on_annotation_id  (annotation_id) UNIQUE
#  index_highlight_returns_on_shown_on       (shown_on)
#
# Foreign Keys
#
#  annotation_id  (annotation_id => annotations.id) ON DELETE => cascade
#
RSpec.describe HighlightReturn do
  let(:user) { create(:user) }

  before { travel_to Time.zone.local(2027, 3, 10, 9) }

  # A highlight in a book read up to `read`, made some time ago.
  def highlight(at: 0.2, read: 0.5, ago: 30.days, user: self.user, book: create(:book, status: "ready"), **attributes)
    create(:reading_progress, user:, book:, percentage: read) if read && !user.reading_progresses.exists?(book:)
    locator = build(:annotation).locator.deep_merge("locations" => { "totalProgression" => at })
    create(:annotation, user:, book:, locator:, created_at: ago.ago, **attributes)
  end

  def today(user = self.user) = described_class.today(user.reload).map(&:annotation)

  describe ".today" do
    it "is empty, and writes nothing, when there is nothing worth showing" do
      highlight(ago: 6.days)
      expect(today).to eq([])
      expect(user.reload.highlights_returned_on).to be_nil
    end

    it "picks three and keeps the same ones all day, whatever is highlighted or asked meanwhile" do
      8.times { highlight }
      first = today
      expect(first.size).to eq(3)

      travel_to Time.zone.local(2027, 3, 10, 23, 59)
      3.times { highlight }
      expect(today).to eq(first)

      travel_to Time.zone.local(2027, 3, 11, 0, 1)
      expect(today.size).to eq(3)
      expect(today & first).to eq([])
    end

    it "never shows more than three a day, even when those shown are answered or deleted" do
      6.times { highlight }
      shown = today
      described_class.of(user).find_by!(annotation: shown.first).keep!
      described_class.of(user).find_by!(annotation: shown.second).dismiss!
      expect(today).to eq([ shown.third ])

      shown.each(&:destroy!)
      expect(today).to eq([])
    end

    it "shows different books when there is a choice, else several passages of the same one" do
      book = create(:book, status: "ready")
      4.times { highlight(book:) }
      other = highlight
      expect(today).to include(other)
      expect(today.size).to eq(3)
    end

    it "keeps the readers apart" do
      mine = highlight
      theirs = highlight(user: create(:user))
      expect(today).to eq([ mine ])
      expect(today(theirs.user)).to eq([ theirs ])
    end

    it "brings back the ones to show again first, then the ones never shown, then those left without an answer" do
      due, fresh, ignored, early = Array.new(4) { highlight }
      create(:highlight_return, annotation: due, shown_on: 14.days.ago, interval_days: 14, due_on: Date.current)
      create(:highlight_return, annotation: ignored, shown_on: 7.days.ago)
      create(:highlight_return, annotation: early, shown_on: 13.days.ago, interval_days: 14, due_on: Date.tomorrow)
      expect(today).to contain_exactly(due, fresh, ignored)

      travel 1.day
      expect(today).to eq([ early ])
    end

    it "leaves the ones without an answer alone for a week" do
      highlight
      today
      travel 6.days
      expect(today).to eq([])
      travel 1.day
      expect(today.size).to eq(1)
    end

    it "never brings back a dismissed one" do
      highlight
      today
      described_class.of(user).sole.dismiss!
      [ 1.day, 1.year, 5.years ].each do |time|
        travel time
        expect(today).to eq([])
      end
    end

    describe "the day" do
      it "is that of the reader's time zone" do
        6.times { highlight }
        first = Time.use_zone("Pacific/Auckland") { today } # already 22:00
        travel 3.hours
        expect(Time.use_zone("Pacific/Auckland") { today } & first).to eq([])
      end

      it "stays the later one on a device that is still the day before" do
        6.times { highlight }
        travel_to Time.utc(2027, 3, 10, 12)
        east = Time.use_zone("Pacific/Auckland") { today }
        expect(Time.use_zone("America/Los_Angeles") { today }).to eq(east)
      end
    end

    describe "without spoilers" do
      it "holds back what is ahead of the position after a book is started again" do
        early = highlight(at: 0.1, read: 1)
        highlight(at: 0.9, book: early.book)
        expect(user.read_statuses.sole).to be_read
        user.reading_progresses.sole.update!(percentage: 0.15)
        expect(today).to eq([ early ])
      end

      it "takes back one of today's as soon as the reader starts over" do
        highlight(at: 0.3)
        expect(today.size).to eq(1)
        user.reading_progresses.sole.update!(percentage: 0.01)
        expect(today).to eq([])
      end

      it "shows everything of a book marked as read since, and nothing of a book without any position" do
        marked = highlight(at: 0.9, read: 0.2)
        highlight(at: 0.1, read: nil)
        travel 1.hour
        ReadStatus.set(user:, book: marked.book, status: :read)
        expect(today).to eq([ marked ])
      end

      it "does not take a position read before the mark, and sent after it, for a new start" do
        marked = highlight(at: 0.9, read: 0.2)
        travel 2.hours
        ReadStatus.set(user:, book: marked.book, status: :read)
        travel 1.hour
        ReadingProgress.save_for!(user:, book: marked.book, locator: marked.locator, percentage: 0.3, read_at: 2.hours.ago)
        expect(today).to eq([ marked ])
      end

      it "waits for the end of the book when the highlight does not say where it is" do
        vague = highlight(at: nil, read: 0.9)
        expect(today).to eq([])
        user.reading_progresses.sole.update!(percentage: 1)
        expect(today).to eq([ vague ])
      end

      it "counts the page being read, whose position is rounded" do
        expect([ highlight(at: 0.43217, read: 0.4322), highlight(at: 0.43214, read: 0.4321) ]).to match_array(today)
      end
    end

    it "leaves out the books that cannot be opened" do
      highlight(book: create(:book, status: "ready", removed_at: Time.current))
      highlight(book: create(:book, status: "missing"))
      expect(today).to eq([])
    end
  end

  describe "answers" do
    subject(:highlight_return) { create(:highlight_return, annotation: highlight) }

    it "keeps for two weeks, then twice as long each time, up to a year" do
      gaps = Array.new(6) do
        highlight_return.keep!
        gap = (highlight_return.due_on - highlight_return.shown_on).to_i
        highlight_return.update!(shown_on: highlight_return.due_on, due_on: nil)
        gap
      end
      expect(gaps).to eq([ 14, 28, 56, 112, 224, 365 ])
    end

    it "counts the same answer from two devices once" do
      2.times { described_class.find(highlight_return.id).keep! }
      expect(highlight_return.reload.interval_days).to eq(14)
    end

    it "can undo a dismissal, and a late answer from another device does not" do
      highlight_return.dismiss!
      highlight_return.keep!
      expect(highlight_return.reload).to have_attributes(dismissed_at: be_present, due_on: nil)
      highlight_return.restore!
      expect(described_class.unanswered).to eq([ highlight_return ])
    end

    it "leaves the highlight as it was for the clients that sync it" do
      expect { highlight_return.keep! }.not_to(change { highlight_return.annotation.reload.updated_at })
    end
  end
end
