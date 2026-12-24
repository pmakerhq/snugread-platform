require "rails_helper"

# == Schema Information
#
# Table name: read_statuses
#
#  id          :integer          not null, primary key
#  chosen_at   :datetime
#  finished_at :datetime
#  source      :integer          default("manual"), not null
#  status      :integer          not null
#  created_at  :datetime         not null
#  updated_at  :datetime         not null
#  book_id     :integer          not null
#  user_id     :integer          not null
#
# Indexes
#
#  index_read_statuses_on_book_id                            (book_id)
#  index_read_statuses_on_user_id                            (user_id)
#  index_read_statuses_on_user_id_and_book_id                (user_id,book_id) UNIQUE
#  index_read_statuses_on_user_id_and_status_and_updated_at  (user_id,status,updated_at)
#  index_read_statuses_on_user_id_and_updated_at             (user_id,updated_at)
#
# Foreign Keys
#
#  book_id  (book_id => books.id) ON DELETE => cascade
#  user_id  (user_id => users.id) ON DELETE => cascade
#
RSpec.describe ReadStatus, :library_roots, type: :model do
  let(:user) { create(:user) }
  let(:book) { create(:book, status: "ready") }

  describe "validations" do
    it "allows one status per user and book" do
      create(:read_status, user:, book:)

      expect { create(:read_status, user:, book:) }.to raise_error(ActiveRecord::RecordNotUnique)
    end

    it "rejects an unknown status" do
      expect(build(:read_status, status: "bogus")).not_to be_valid
    end
  end

  describe "finished_at" do
    it "is set when the status becomes read and kept while it stays read" do
      status = described_class.set(user:, book:, status: :read)
      finished = status.finished_at
      expect(finished).to be_present

      travel(1.hour) { described_class.set(user:, book:, status: :read) }
      expect(status.reload.finished_at).to eq(finished)
    end

    it "is cleared when leaving read" do
      described_class.set(user:, book:, status: :read)

      expect(described_class.set(user:, book:, status: :reading).finished_at).to be_nil
    end
  end

  describe ".set" do
    it "creates then updates the same row, last write wins" do
      described_class.set(user:, book:, status: :to_read)
      described_class.set(user:, book:, status: :reading)

      expect(user.read_statuses.where(book:).pluck(:status)).to eq([ "reading" ])
    end
  end

  describe ".set with the time of the choice" do
    let(:book) { create(:book, status: "ready", created_at: 3.years.ago) }

    def choose(status, at:) = described_class.set(user:, book:, status:, at:)
    def current = user.read_statuses.find_by(book:)

    it "keeps the latest choice, whatever the order of arrival" do
      choose(:reading, at: 1.hour.ago)

      expect(choose(:to_read, at: 2.hours.ago)).to be_reading
      expect(choose(:read, at: 30.minutes.ago)).to be_read
      expect(current).to be_read
    end

    it "gives a tie to the one sent, so that a retry changes nothing" do
      at = 1.hour.ago
      choose(:reading, at:)
      expect(choose(:read, at:)).to be_read

      saved = current.attributes
      choose(:read, at:)
      expect(current.attributes).to eq(saved)
    end

    it "dates the end of the book from the choice" do
      at = 1.year.ago.floor(3)

      expect(choose(:read, at:).reload).to have_attributes(finished_at: at, updated_at: be_within(1.minute).of(Time.current))
      expect(YearInReading.new(user:, year: at.year).marked_count).to eq(1)
    end

    it "keeps the time of a choice made again, without listing the status as changed" do
      travel_to(2.hours.ago) { described_class.set(user:, book:, status: :read) }
      changed = current.updated_at
      described_class.set(user:, book:, status: :read)

      expect(current.updated_at).to eq(changed)
      expect(choose(:reading, at: 1.hour.ago)).to be_read
    end

    it "compares with the last change of a status from before times were kept" do
      create(:read_status, user:, book:, status: :reading, updated_at: 1.hour.ago)

      expect(choose(:read, at: 2.hours.ago)).to be_reading
      expect(choose(:read, at: 1.minute.ago)).to be_read
    end

    it "keeps a status cleared since, and answers with its tombstone" do
      described_class.set(user:, book:, status: :reading)
      described_class.clear(user:, book:)

      expect(choose(:read, at: 1.hour.ago)).to have_attributes(deleted: true, book_id: book.id, updated_at: Deletion.sole.deleted_at)
      expect(current).to be_nil
      expect(Deletion.count).to eq(1)

      described_class.set(user:, book:, status: :read)
      expect(current).to be_read
      expect(Deletion.count).to eq(0)
    end

    it "keeps the automatic end of a book reached since" do
      described_class.record_progress(user:, book:, percentage: 1.0, at: 1.hour.ago)

      expect(choose(:reading, at: 2.hours.ago)).to be_read.and be_automatic
    end

    it "marks as read a book opened again since, like when both arrive in order" do
      described_class.record_progress(user:, book:, percentage: 0.1, at: 1.hour.ago)

      expect(choose(:to_read, at: 2.hours.ago)).to be_reading
      expect(choose(:read, at: 2.hours.ago)).to be_read.and be_manual
    end

    it "refuses an unknown status, even an old one" do
      choose(:reading, at: 1.hour.ago)

      expect { choose(:abandoned, at: 2.hours.ago) }.to raise_error(ActiveRecord::RecordInvalid)
    end
  end

  describe ".record_progress" do
    def progress(percentage) = described_class.record_progress(user:, book:, percentage:)
    def current = user.read_statuses.find_by(book:)

    it "does nothing at zero progress" do
      progress(0.0)

      expect(current).to be_nil
    end

    it "starts reading from no status" do
      progress(0.1)

      expect(current).to have_attributes(status: "reading", source: "automatic")
    end

    it "moves to_read to reading, automatically" do
      described_class.set(user:, book:, status: :to_read)
      progress(0.2)

      expect(current).to have_attributes(status: "reading", source: "automatic")
    end

    it "keeps a manual reading status as is" do
      described_class.set(user:, book:, status: :reading)
      progress(0.3)

      expect(current).to have_attributes(status: "reading", source: "manual")
    end

    it "marks read with finished_at at 98%" do
      progress(0.1)
      progress(0.98)

      expect(current).to have_attributes(status: "read", source: "automatic", finished_at: be_present)
    end

    it "marks read straight from no status" do
      progress(1.0)

      expect(current).to be_read
    end

    it "does not finish below 98%" do
      progress(0.979)

      expect(current).to be_reading
    end

    it "never downgrades read" do
      described_class.set(user:, book:, status: :read)
      progress(0.1)

      expect(current).to have_attributes(status: "read", source: "manual")
    end

    it "applies again from scratch after a manual clear" do
      described_class.set(user:, book:, status: :read)
      user.read_statuses.delete_all
      progress(0.5)

      expect(current).to be_reading
    end
  end

  describe ".record_progress with positions read offline" do
    let(:book) { create(:book, status: "ready", created_at: 1.year.ago) }

    def progress(percentage, at:) = described_class.record_progress(user:, book:, percentage:, at:)
    def current = user.read_statuses.find_by(book:)

    it "follows a choice made before them, whenever it arrived" do
      described_class.set(user:, book:, status: :to_read, at: 2.hours.ago)
      progress(0.2, at: 1.hour.ago)

      expect(current).to be_reading
    end

    it "leaves a status cleared since alone" do
      described_class.set(user:, book:, status: :to_read)
      described_class.clear(user:, book:)
      progress(1.0, at: 1.hour.ago)
      expect(current).to be_nil

      progress(0.2, at: Time.current)
      expect(current).to be_reading
    end

    it "finishes a book opened again since on another device" do
      progress(0.1, at: 1.hour.ago)
      progress(1.0, at: 2.hours.ago)

      expect(current).to be_read
    end
  end

  describe "Book.with_read_status" do # rubocop:disable RSpec/MultipleMemoizedHelpers
    let!(:to_read) { create(:book, status: "ready") }
    let!(:reading) { create(:book, status: "ready") }
    let!(:read) { create(:book, status: "ready") }
    let!(:untouched) { create(:book, status: "ready") }
    let(:other) { create(:user) }

    before do
      described_class.set(user:, book: to_read, status: :to_read)
      described_class.set(user:, book: reading, status: :reading)
      described_class.set(user:, book: read, status: :read)
      described_class.set(user: other, book: untouched, status: :read)
    end

    it "filters on each status for the user only" do
      expect(Book.with_read_status(user, "to_read")).to contain_exactly(to_read)
      expect(Book.with_read_status(user, :reading)).to contain_exactly(reading)
      expect(Book.with_read_status(user, "read")).to contain_exactly(read)
    end

    it "finds books without status, including those another user marked" do
      expect(Book.with_read_status(user, "none")).to contain_exactly(book, untouched)
    end
  end

  it "is deleted with its user and its book" do
    status = create(:read_status, user:, book:)
    user.destroy
    expect(described_class.exists?(status.id)).to be(false)
  end
end
