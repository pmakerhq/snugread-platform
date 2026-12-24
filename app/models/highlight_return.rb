# Highlights that come back (docs/v2.md, section 10): at most three a day, the same ones all day on every device.
#
# A highlight can come back a week after it was made. "Show again later" brings it back two weeks after that day, then
# twice as long each time, up to a year. "Not this one" stops it for good. Without an answer it goes to the end of the
# line. Nothing counts what was answered or missed.
#
# No spoiler: only passages the reader has been past, with the same caution as Books::ReadText. After starting a book
# again, its later highlights wait until the reader gets there.
# == Schema Information
#
# Table name: highlight_returns
#
#  id            :integer          not null, primary key
#  dismissed_at  :datetime
#  due_on        :date
#  interval_days :integer          default(0), not null
#  shown_on      :date             not null
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#  annotation_id :integer          not null
#
# Indexes
#
#  index_highlight_returns_on_annotation_id  (annotation_id) UNIQUE
#  index_highlight_returns_on_shown_on       (shown_on)
#
# Foreign Keys
#
#  annotation_id  (annotation_id => annotations.id) ON DELETE => cascade
#
class HighlightReturn < ApplicationRecord
  PER_DAY = 3
  REST = 7.days
  INTERVALS = (14..365)

  belongs_to :annotation

  scope :unanswered, -> { where(due_on: nil, dismissed_at: nil) }

  class << self
    def of(user) = where(annotation: user.annotations)

    # Those of today still without an answer. Days are those of Time.zone (ReaderTimeZone).
    def today(user)
      day = Date.current
      pick(user, day)
      return none unless picked?(user, day)

      of(user).unanswered.where(shown_on: user.highlights_returned_on, annotation_id: readable(user).select(:id)).order(:id)
        .preload(annotation: { book: :authors })
    end

    private
      # A device further east may have started the next day already: its three stay.
      def picked?(user, day) = user.highlights_returned_on.present? && user.highlights_returned_on >= day

      # Written once a day, and never when there is nothing to show.
      def pick(user, day)
        return if picked?(user, day) || candidates(user, day).empty?

        # Two devices opened at the same time get the same three.
        user.with_lock do
          next if picked?(user, day)

          rows = candidates(user, day).pluck(:id, :book_id)
          # Three books rather than three pages of one, when there is a choice.
          (rows.uniq(&:last) | rows).first(PER_DAY).each do |annotation_id, _|
            find_or_initialize_by(annotation_id:).update!(shown_on: day, due_on: nil)
          end
          user.update_columns(highlights_returned_on: day)
        end
      end

      # Kept ones that are due, then those never shown, then those left without an answer, oldest first.
      def candidates(user, day)
        readable(user).left_joins(:highlight_return).where(annotations: { created_at: ..REST.ago }, highlight_returns: { dismissed_at: nil })
          .where("highlight_returns.id IS NULL OR highlight_returns.due_on <= :day OR (highlight_returns.due_on IS NULL AND highlight_returns.shown_on <= :rested)",
                 day:, rested: day - REST)
          .order(Arel.sql("highlight_returns.due_on IS NULL, highlight_returns.due_on, highlight_returns.shown_on, RANDOM()"))
      end

      # In a book that opens, and behind the reader: before the current position, or anywhere in a book marked as read
      # since. A highlight that does not say where it is waits for the end of the book.
      def readable(user)
        user.annotations.joins(:book).merge(Book.browsable.ready)
          .joins("LEFT JOIN reading_progresses ON reading_progresses.book_id = annotations.book_id AND reading_progresses.user_id = annotations.user_id")
          .joins("LEFT JOIN read_statuses ON read_statuses.book_id = annotations.book_id AND read_statuses.user_id = annotations.user_id")
          .where(<<~SQL.squish, read: ReadStatus.statuses[:read], manual: ReadStatus.sources[:manual], rounding: 0.0001)
            (read_statuses.status = :read AND (reading_progresses.id IS NULL OR
              (read_statuses.source = :manual AND read_statuses.updated_at > reading_progresses.updated_at)))
            OR reading_progresses.percentage >= 1
            OR json_extract(annotations.locator, '$.locations.totalProgression') <= reading_progresses.percentage + :rounding
          SQL
      end
  end

  # "Show again later". Answering twice, from two devices, counts once.
  def keep!
    with_lock do
      next if due_on || dismissed_at

      days = (interval_days * 2).clamp(INTERVALS)
      update!(interval_days: days, due_on: shown_on + days)
    end
  end

  # "Not this one", for good unless undone.
  def dismiss! = update!(dismissed_at: dismissed_at || Time.current)
  def restore! = update!(dismissed_at: nil)
end
