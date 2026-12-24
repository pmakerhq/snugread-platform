# "Something else" on the Tonight section: the user does not want this book today, on any device.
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
class TonightRefusal < ApplicationRecord
  # The day ends when a late reader goes to bed, not at midnight.
  LATE_HOURS = 4.hours

  belongs_to :user
  belongs_to :book

  scope :active, -> { where(expires_at: Time.current..) }

  # The device that refuses knows its time zone, so the end of its day is stored and other devices need no zone.
  # Without a zone, 24 hours: never shorter than what is left of the day, wherever the user is.
  def self.refuse!(user:, book:, zone: nil)
    where(user:).where(expires_at: ...Time.current).delete_all
    expires_at = zone ? zone.now.tomorrow.beginning_of_day + LATE_HOURS : 24.hours.from_now
    upsert({ user_id: user.id, book_id: book.id, expires_at: }, unique_by: %i[ user_id book_id ])
  end
end
