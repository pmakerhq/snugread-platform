require "rails_helper"

# == Schema Information
#
# Table name: reading_sessions
#
#  id             :integer          not null, primary key
#  device_name    :string
#  ended_at       :datetime         not null
#  finished       :boolean          default(FALSE), not null
#  pages_read     :integer          default(0), not null
#  progress_delta :decimal(5, 4)    default(0.0), not null
#  started_at     :datetime         not null
#  created_at     :datetime         not null
#  updated_at     :datetime         not null
#  book_id        :integer          not null
#  user_id        :integer          not null
#
# Indexes
#
#  index_reading_sessions_on_book_id                           (book_id)
#  index_reading_sessions_on_user_id                           (user_id)
#  index_reading_sessions_on_user_id_and_book_id_and_ended_at  (user_id,book_id,ended_at)
#  index_reading_sessions_on_user_id_and_started_at            (user_id,started_at)
#
# Foreign Keys
#
#  book_id  (book_id => books.id) ON DELETE => cascade
#  user_id  (user_id => users.id)
#
RSpec.describe ReadingSession do
  it { is_expected.to belong_to(:user) }
  it { is_expected.to belong_to(:book) }
  it { is_expected.to validate_numericality_of(:pages_read).only_integer.is_greater_than_or_equal_to(0) }
  it { is_expected.to validate_numericality_of(:progress_delta).is_greater_than_or_equal_to(0) }

  it "rejects an end before the start" do
    session = build(:reading_session, started_at: Time.current, ended_at: 1.minute.ago)
    expect(session).not_to be_valid
  end

  it "is deleted with its book" do
    session = create(:reading_session)
    session.book.destroy
    expect(described_class.exists?(session.id)).to be(false)
  end

  it "counts minutes" do
    expect(build(:reading_session, started_at: 10.minutes.ago, ended_at: Time.current).minutes).to eq(10)
  end
end
