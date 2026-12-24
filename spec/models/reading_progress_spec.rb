require "rails_helper"

# == Schema Information
#
# Table name: reading_progresses
#
#  id               :integer          not null, primary key
#  device_name      :string(100)
#  locator          :json             not null
#  percentage       :decimal(5, 4)    default(0.0), not null
#  recap_offered_at :datetime
#  created_at       :datetime         not null
#  updated_at       :datetime         not null
#  book_id          :integer          not null
#  user_id          :integer          not null
#
# Indexes
#
#  index_reading_progresses_on_book_id                 (book_id)
#  index_reading_progresses_on_user_id                 (user_id)
#  index_reading_progresses_on_user_id_and_book_id     (user_id,book_id) UNIQUE
#  index_reading_progresses_on_user_id_and_updated_at  (user_id,updated_at)
#
# Foreign Keys
#
#  book_id  (book_id => books.id) ON DELETE => cascade
#  user_id  (user_id => users.id)
#
RSpec.describe ReadingProgress do
  subject(:progress) { build(:reading_progress) }

  it { is_expected.to belong_to(:user) }
  it { is_expected.to belong_to(:book) }
  it { is_expected.to validate_uniqueness_of(:book_id).scoped_to(:user_id) }
  it { is_expected.to validate_length_of(:device_name).is_at_most(100) }

  it "is valid with a locator and a percentage" do
    expect(progress).to be_valid
  end

  it "accepts the boundaries 0.0 and 1.0 and rejects values outside" do
    expect([ 0, 1, "0.5" ].map { |value| build(:reading_progress, percentage: value).valid? }).to all(be true)
    expect([ -0.1, 1.01, "abc", nil ].map { |value| build(:reading_progress, percentage: value).valid? }).to all(be false)
  end

  it "requires a locator object with an href or locations" do
    expect(build(:reading_progress, locator: { "locations" => { "totalProgression" => 0.1 } })).to be_valid
    expect([ {}, "text", [ 1 ], nil, { "title" => "x" } ].map { |value| build(:reading_progress, locator: value).valid? }).to all(be false)
  end

  it "accepts null and unknown locator fields" do
    progress.locator = { "href" => "a", "type" => nil, "text" => nil, "extra" => 1,
                         "locations" => { "progression" => 0, "totalProgression" => 0.5, "position" => 3, "fragments" => [ "page=3" ], "cfi" => nil, "other" => [] } }
    expect(progress).to be_valid
  end

  {
    "href" => { "href" => 1 }, "type" => { "type" => [] }, "title" => { "title" => {} },
    "locations" => { "locations" => "str" }, "text" => { "text" => [ "a" ] }, "text.highlight" => { "text" => { "highlight" => 1 } },
    "locations.progression" => { "locations" => { "progression" => "0.1" } },
    "locations.totalProgression" => { "locations" => { "totalProgression" => "abc" } },
    "locations.position" => { "locations" => { "position" => 3.5 } },
    "locations.fragments" => { "locations" => { "fragments" => [ "page=3", 3 ] } },
    "locations.cfi" => { "locations" => { "cfi" => true } }
  }.each do |field, wrong|
    it "rejects a locator whose #{field} has the wrong type" do
      progress.locator = { "href" => "a" }.merge(wrong)
      progress.validate
      expect(progress.errors.details[:locator]).to eq([ { error: :wrong_type, field: field } ])
    end
  end

  it "rejects a locator over 10 KB" do
    progress.locator = { "href" => "a.xhtml", "title" => "x" * 11.kilobytes }
    expect(progress).not_to be_valid
    expect(progress.errors[:locator]).to be_present
  end

  describe ".save_for!" do
    let(:user) { create(:user) }
    let(:book) { create(:book) }
    let(:locator) { { "href" => "a.xhtml" } }

    it "keeps one row per user and book" do
      described_class.save_for!(user: user, book: book, locator: locator, percentage: 0.1)
      described_class.save_for!(user: user, book: book, locator: locator, percentage: 0.5)

      expect(user.reading_progresses.pluck(:percentage)).to eq([ 0.5 ])
    end

    it "retries once when a concurrent write wins the race" do
      calls = 0
      allow_any_instance_of(described_class).to receive(:update!).and_wrap_original do |original, *args| # rubocop:disable RSpec/AnyInstance
        calls += 1
        raise ActiveRecord::RecordNotUnique if calls == 1

        original.call(*args)
      end

      expect { described_class.save_for!(user: user, book: book, locator: locator, percentage: 0.3) }.to change(described_class, :count).by(1)
    end
  end

  describe ".device_name_from" do
    it "names the browser and the system" do
      firefox = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10.15; rv:133.0) Gecko/20100101 Firefox/133.0"
      pixel = "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 Chrome/126.0 Mobile Safari/537.36"
      expect(described_class.device_name_from(firefox)).to eq("Firefox on macOS")
      expect(described_class.device_name_from(pixel)).to eq("Chrome on Android")
      expect(described_class.device_name_from(nil)).to be_nil
    end
  end

  it "is deleted with its book and its user" do
    progress.save!
    expect { progress.book.destroy }.to change(described_class, :count).by(-1)
  end

  describe "read status" do
    it "moves the status to reading, then read, as progress is saved" do
      progress.percentage = 0.3
      progress.save!
      expect(progress.user.read_statuses.find_by(book: progress.book)).to have_attributes(status: "reading", source: "automatic")

      progress.update!(percentage: 0.99)
      expect(progress.user.read_statuses.find_by(book: progress.book)).to have_attributes(status: "read", source: "automatic")
    end
  end
end
