# One reading position per user and book, stored as a Readium Locator (docs/decisions/0001-web-reader.md).
# Conflicts between devices: the last write wins. Every write also feeds ReadingSessions::Recorder.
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
class ReadingProgress < ApplicationRecord
  # Away from a book for this long, a reader may want to know where the story was.
  RECAP_AFTER = 14.days

  belongs_to :user
  belongs_to :book

  validates :percentage, numericality: { greater_than_or_equal_to: 0, less_than_or_equal_to: 1 }
  validates :device_name, length: { maximum: 100 }
  validates :book_id, uniqueness: { scope: :user_id }
  validates :locator, locator: true

  after_save_commit { ReadStatus.record_progress(user:, book:, percentage:) }

  # Creates or updates the single row of this user and book. Two simultaneous first writes race on the
  # unique index: the loser retries once and updates the winner's row.
  def self.save_for!(user:, book:, **attributes)
    attempts = 0
    begin
      find_or_initialize_by(user: user, book: book).tap do |progress|
        previous = progress.persisted? ? progress.slice(:percentage, :locator) : {}
        transaction do
          progress.update!(attributes)
          ReadingSessions::Recorder.record(user: user, book: book, percentage: progress.percentage, locator: progress.locator,
            previous_percentage: previous[:percentage], previous_locator: previous[:locator], device_name: progress.device_name)
        end
      end
    rescue ActiveRecord::RecordNotUnique
      attempts += 1
      retry if attempts < 2
      raise
    end
  end

  # Whether to offer a recap to the reader who opens the book now. True once for each absence, whatever the
  # number of devices.
  def claim_recap_offer
    return false if updated_at > RECAP_AFTER.ago || percentage >= ReadStatus::FINISHED_AT || Books::ReadText.new(book:, user:).sections.empty?

    self.class.where(id:).where("recap_offered_at IS NULL OR recap_offered_at < updated_at").update_all(recap_offered_at: Time.current).positive?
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
end
