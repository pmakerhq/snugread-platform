# A stretch of reading of one book by one user, built from progress writes by ReadingSessions::Recorder.
# Sessions of two devices may overlap: statistics add them up.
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
class ReadingSession < ApplicationRecord
  belongs_to :user
  belongs_to :book

  validates :started_at, :ended_at, presence: true
  validates :progress_delta, numericality: { greater_than_or_equal_to: 0 }
  validates :pages_read, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :device_name, length: { maximum: 100 }
  validate :ends_after_start

  def minutes = ((ended_at - started_at) / 60).round

  private
    def ends_after_start
      errors.add(:ended_at, :before_start) if started_at && ended_at && ended_at < started_at
    end
end
