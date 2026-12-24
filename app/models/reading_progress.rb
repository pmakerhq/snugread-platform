# One reading position per user and book, stored as a Readium Locator (docs/decisions/0001-web-reader.md).
# Conflicts between devices: the position read last wins, whatever the order of arrival. Every write also feeds
# ReadingSessions::Recorder.
# == Schema Information
#
# Table name: reading_progresses
#
#  id               :integer          not null, primary key
#  device_name      :string(100)
#  locator          :json             not null
#  percentage       :decimal(5, 4)    default(0.0), not null
#  recap_offered_at :datetime
#  read_at          :datetime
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
class ReadingProgress < ApplicationRecord
  # Away from a book for this long, a reader may want to know where the story was.
  RECAP_AFTER = 14.days

  belongs_to :user
  belongs_to :book

  validates :percentage, numericality: { greater_than_or_equal_to: 0, less_than_or_equal_to: 1 }
  validates :device_name, length: { maximum: 100 }
  validates :book_id, uniqueness: { scope: :user_id }
  validates :locator, locator: true

  after_save_commit { ReadStatus.record_progress(user:, book:, percentage:, at: read_at) }

  # The position of another device that this write went against, either way: replaced, or kept because it is later.
  # Only set for a device that says what it knew (`known_at`), so that it can offer the other place to the reader.
  attr_reader :other

  # When the reader was last in the book, in SQL. Never updated_at: a position read without network arrives days later.
  READ_AT = "COALESCE(reading_progresses.read_at, reading_progresses.updated_at)".freeze

  # Older rows only know when they were written. In milliseconds, like the times clients send back.
  def read_at = super || updated_at&.floor(3)

  # Saves the position of this user and book, and the reading time that led to it.
  # read_at: when it was read, now by default. trail: the positions before it that the device could not send, oldest
  # first ({ locator:, percentage:, read_at: }). known_at: read_at of the last position the device saw from the server.
  def self.save_for!(user:, book:, read_at: nil, trail: [], known_at: nil, **attributes)
    attempts = 0
    begin
      # The read is inside the transaction (immediate in SQLite): two devices are compared one after the other.
      transaction do
        find_or_initialize_by(user: user, book: book).tap do |progress|
          progress.receive!(attributes, read_at: (read_at || Time.current).floor(3), trail: trail, known_at: known_at)
        end
      end
    rescue ActiveRecord::RecordNotUnique
      attempts += 1
      retry if attempts < 2
      raise
    end
  end

  def receive!(attributes, read_at:, trail:, known_at:)
    stored = persisted? ? { locator: locator, percentage: percentage, read_at: self.read_at, device_name: device_name } : nil
    assign_attributes(attributes)
    validate!
    steps = trail + [ { locator: locator, percentage: percentage, read_at: read_at } ]
    record_reading(steps, stored)
    @other = stored if stored && known_at && stored[:read_at] > known_at && steps.none? { _1[:read_at] == stored[:read_at] }

    if stored && stored[:read_at] > read_at
      restore_attributes
    else
      update!(read_at: read_at)
    end
    SharedGoalMember.catch_up(user: user, book: book, steps: steps)
  end

  # Whether to offer a recap to the reader who opens the book now. True once for each absence, whatever the
  # number of devices.
  def claim_recap_offer
    return false if read_at > RECAP_AFTER.ago || percentage >= ReadStatus::FINISHED_AT || Books::ReadText.new(book:, user:).sections.empty?

    self.class.where(id:).where("recap_offered_at IS NULL OR recap_offered_at < #{READ_AT}").update_all(recap_offered_at: Time.current).positive?
  end

  # "Firefox on macOS" from a User-Agent header; nil when nothing is recognizable.
  def self.device_name_from(user_agent)
    agent = user_agent.to_s
    browser = case agent
    when /Edg(?:e|A|iOS)?\// then "Edge"
    when /OPR\/|Opera/ then "Opera"
    when /Firefox\/|FxiOS/ then "Firefox"
    when /Chrome\/|CriOS/ then "Chrome"
    when /Safari\// then "Safari"
    end
    system = case agent
    when /Android/ then "Android"
    when /iPhone|iPad|iPod/ then "iOS"
    when /Windows/ then "Windows"
    when /Mac OS X|Macintosh/ then "macOS"
    when /CrOS/ then "ChromeOS"
    when /Linux|X11/ then "Linux"
    end
    [ browser, system ].compact.join(" on ").presence if browser || system
  end

  private
    # The first step continues from the stored position, unless that one was read later, on another device.
    def record_reading(steps, stored)
      previous = stored if stored.nil? || stored[:read_at] <= steps.first[:read_at]
      previous ||= steps.first if stored
      steps.each do |step|
        ReadingSessions::Recorder.record(user: user, book: book, percentage: step[:percentage], locator: step[:locator], now: step[:read_at],
          previous_percentage: previous&.dig(:percentage), previous_locator: previous&.dig(:locator), device_name: device_name)
        ReadStatus.record_progress(user: user, book: book, percentage: step[:percentage], at: step[:read_at])
        previous = step
      end
    end
end
