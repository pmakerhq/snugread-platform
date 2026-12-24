# What a user thinks of a book: to read, reading or read. No row means no status.
# Set by hand, or moved forward by reading progress (see .record_progress).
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
class ReadStatus < ApplicationRecord
  # Progress at or above this fraction (0.0-1.0) counts as finished.
  FINISHED_AT = 0.98

  include Syncable
  self.sync_key = :book_id

  belongs_to :user
  belongs_to :book

  enum :status, { to_read: 0, reading: 1, read: 2 }, validate: true
  enum :source, { manual: 0, automatic: 1 }, validate: true

  # When the status was chosen or reached, in SQL. Never updated_at: a choice made without network arrives days later.
  CHOSEN_AT = "COALESCE(read_statuses.chosen_at, read_statuses.updated_at)".freeze

  before_save :track_finished_at, if: :will_save_change_to_status?
  # The book has a status again: clients get this row only, not the deletion of the previous one.
  after_create { Deletion.where(user: user, record_type: self.class.name, record_id: book_id).delete_all }

  # Marked as read by hand: there without a reading position.
  after_save_commit -> { SharedGoalMember.catch_up(user:, book:) }, if: -> { read? && manual? }

  scope :recent_first, -> { order(updated_at: :desc, id: :desc) }

  # The latest choice wins, whatever the order of arrival; a tie goes to this one, so that it can be sent twice.
  # Returns what is kept: this choice, a later one, or the tombstone of a status cleared later.
  def self.set(user:, book:, status:, source: :manual, at: Time.current)
    attributes = { status:, source:, chosen_at: at.floor(3) }
    new(user:, book:, **attributes).validate!

    # The read is inside the transaction (immediate in SQLite): two devices are compared one after the other.
    transaction do
      kept = latest(user:, book:)
      next kept if kept&.overrides?(status, attributes[:chosen_at])

      record = kept&.persisted? ? kept : new(user:, book:)
      record.assign_attributes(attributes)
      # The same status chosen again is not a change to sync.
      record.save!(touch: record.status_changed? || record.source_changed?)
      record
    end
  end

  # The status of a book, or the tombstone of a cleared one. nil when it never had any.
  def self.latest(user:, book:)
    user.read_statuses.find_by(book: book) ||
      Deletion.where(user: user, record_type: name, record_id: book.id).pick(:deleted_at)&.then { new(user:, book:, deleted: true, updated_at: _1) }
  end

  def self.clear(user:, book:)
    user.read_statuses.where(book: book).destroy_all
  end

  # Automatic rules, called with the progress fraction (0.0-1.0) of the user's reading.
  # They only move forward, and never touch a status that is already read, or that the user chose or cleared after `at`.
  def self.record_progress(user:, book:, percentage:, at: Time.current)
    current = latest(user:, book:)
    return if current&.read? || (current&.manual? && current.chosen_at > at)

    if percentage >= FINISHED_AT
      set(user:, book:, status: :read, source: :automatic, at:)
    elsif percentage.positive? && (current.nil? || current.deleted? || current.to_read?)
      set(user:, book:, status: :reading, source: :automatic, at:)
    end
  end

  # Statuses of these books for the user, by book id.
  def self.for_books(user, books)
    return {} unless user

    user.read_statuses.where(book_id: books.map(&:id)).index_by(&:book_id)
  end

  # Older rows only know when they were written. In milliseconds, like the times clients send.
  def chosen_at = super || updated_at&.floor(3)

  # Whether this stays when `status`, chosen at `time`, arrives after it. A book opened again after it was marked as read
  # stays read: the automatic "reading" is no choice.
  def overrides?(status, time)
    chosen_at > time && !(automatic? && reading? && status.to_s == "read")
  end

  private
    def track_finished_at
      self.finished_at = read? ? (finished_at || chosen_at || Time.current) : nil
    end
end
