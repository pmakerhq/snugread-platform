# The last position KOReader sent for a document, kept as it came: only KOReader reads its own positions
# exactly. A document that is no book of the library is kept too, so two devices still sync with each other.
# == Schema Information
#
# Table name: koreader_positions
#
#  id         :integer          not null, primary key
#  device     :string           not null
#  document   :string(64)       not null
#  percentage :float            not null
#  progress   :string           not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  device_id  :string
#  user_id    :integer          not null
#
# Indexes
#
#  index_koreader_positions_on_user_id_and_document    (user_id,document) UNIQUE
#  index_koreader_positions_on_user_id_and_updated_at  (user_id,updated_at)
#
# Foreign Keys
#
#  user_id  (user_id => users.id) ON DELETE => cascade
#
class KoreaderPosition < ApplicationRecord
  # Documents kept per user: the oldest go first. A refused position would block the queue of the device.
  MAX_PER_USER = 1000
  # Who a position read elsewhere comes from: never the identifier of a device.
  SERVER_DEVICE = "SnugRead".freeze
  SERVER_DEVICE_ID = "snugread".freeze

  belongs_to :user

  # The reference server serves back no other name.
  validates :document, format: { with: /\A[A-Za-z0-9_]{1,64}\z/ }
  validates :progress, presence: true, length: { maximum: 2000 }
  validates :device, presence: true, length: { maximum: 255 }
  validates :device_id, length: { maximum: 255 }
  validates :percentage, numericality: { in: 0..1 }

  # Stores what a device sent and, for a book of the library, moves the reading position with it.
  def self.push!(user:, document:, **attributes)
    position = new(user:, document:, **attributes)
    position.validate!
    if (book = BookDigest.book_for(user, document))
      locator, percentage = Koreader::Place.to_locator(book, position.progress, position.percentage)
      ReadingProgress.save_for!(user:, book:, locator:, percentage:, device_name: "KOReader (#{position.device})".truncate(100))
    end
    # Saved after the reading position: the newest of the two tells who moved last (.latest).
    stored = user.koreader_positions.find_or_create_by!(document:) { it.assign_attributes(attributes) }
    prune(user) if stored.previously_new_record?
    stored.update!(**attributes, updated_at: Time.current)
    stored
  end

  # What a device asking for this document gets: the last position sent by KOReader, unless the book was
  # read elsewhere since. Nil when there is none, or none KOReader could open.
  def self.latest(user:, document:)
    position = user.koreader_positions.find_by(document:)
    book = BookDigest.book_for(user, document)
    reading = user.reading_progresses.find_by(book:) if book
    return position if reading.nil? || (position && position.updated_at >= reading.updated_at)

    progress, percentage = Koreader::Place.from_locator(book, reading.locator, reading.percentage.to_f)
    return unless progress

    new(user:, document:, progress:, percentage:, device: reading.device_name.presence || SERVER_DEVICE,
      device_id: SERVER_DEVICE_ID, updated_at: reading.updated_at)
  end

  def self.prune(user)
    kept = user.koreader_positions.order(updated_at: :desc, id: :desc).limit(MAX_PER_USER)
    user.koreader_positions.where.not(id: kept.pluck(:id)).delete_all
  end
end
