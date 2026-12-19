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
FactoryBot.define do
  factory :reading_session do
    user
    book
    started_at { 1.hour.ago }
    ended_at { 30.minutes.ago }
    progress_delta { 0.05 }
    pages_read { 10 }
    device_name { "Firefox on macOS" }
  end
end
