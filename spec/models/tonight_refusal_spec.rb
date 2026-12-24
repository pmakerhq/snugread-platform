require "rails_helper"

# == Schema Information
#
# Table name: tonight_refusals
#
#  id         :integer          not null, primary key
#  expires_at :datetime         not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  book_id    :integer          not null
#  user_id    :integer          not null
#
# Indexes
#
#  index_tonight_refusals_on_book_id              (book_id)
#  index_tonight_refusals_on_user_id_and_book_id  (user_id,book_id) UNIQUE
#
# Foreign Keys
#
#  book_id  (book_id => books.id) ON DELETE => cascade
#  user_id  (user_id => users.id) ON DELETE => cascade
#
RSpec.describe TonightRefusal, :library_roots do
  let(:user) { create(:user) }
  let(:book) { create(:book) }
  let(:paris) { ActiveSupport::TimeZone["Europe/Paris"] }

  def refuse_at(time, zone: paris) = travel_to(time) { described_class.refuse!(user:, book:, zone:) }
  def refused_at?(time) = travel_to(time) { described_class.active.exists?(user:, book:) }

  # 00:30 in Paris is still the day before in UTC.
  [ [ 0, 30 ], [ 9, 0 ], [ 23, 50 ] ].each do |hour, minute|
    it "lasts until the night after the user's day when refused at #{hour}:#{minute}" do
      refuse_at(paris.local(2026, 3, 10, hour, minute))

      expect(refused_at?(paris.local(2026, 3, 10, 23, 59))).to be(true)
      expect(refused_at?(paris.local(2026, 3, 11, 3, 59))).to be(true)
      expect(refused_at?(paris.local(2026, 3, 11, 4, 1))).to be(false)
    end
  end

  it "lasts 24 hours when the zone is unknown" do
    now = Time.utc(2026, 3, 10, 21)
    refuse_at(now, zone: nil)

    expect(refused_at?(now + 23.hours)).to be(true)
    expect(refused_at?(now + 25.hours)).to be(false)
  end

  it "keeps one row per book and forgets the old ones of the user" do
    old = create(:tonight_refusal, user:, expires_at: 1.minute.ago)
    other = create(:tonight_refusal, expires_at: 1.minute.ago)
    2.times { described_class.refuse!(user:, book:) }

    expect(user.tonight_refusals.pluck(:book_id)).to eq([ book.id ])
    expect(described_class.where(id: [ old, other ])).to contain_exactly(other)
  end
end
