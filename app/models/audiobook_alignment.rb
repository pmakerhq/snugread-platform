# When each sentence of a book is read in its audiobook, found by a transcription server (AudiobookAlignmentJob) a few
# minutes of audio at a time. Can be made again, but takes hours: kept in the database, dropped when the text changes.
#
# listened: seconds of audio done so far, where the job goes on after a restart. sentences: [ [ time, start, end ], ... ]
# with start and end as shares of the book. The transcript itself is never stored.
# == Schema Information
#
# Table name: audiobook_alignments
#
#  id            :integer          not null, primary key
#  attempts      :integer          default(0), not null
#  error_code    :string
#  listened      :float            default(0.0), not null
#  retry_at      :datetime
#  seconds_spent :float            default(0.0), not null
#  sentences     :json             not null
#  status        :string           not null
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#  audiobook_id  :integer          not null
#  book_id       :integer          not null
#
# Indexes
#
#  index_audiobook_alignments_on_audiobook_id  (audiobook_id) UNIQUE
#  index_audiobook_alignments_on_book_id       (book_id)
#
# Foreign Keys
#
#  audiobook_id  (audiobook_id => audiobooks.id) ON DELETE => cascade
#  book_id       (book_id => books.id) ON DELETE => cascade
#
class AudiobookAlignment < ApplicationRecord
  # A job untouched for this long was lost (killed worker): it can be started again.
  LOST_AFTER = 30.minutes
  ATTEMPTS = 3

  belongs_to :audiobook
  belongs_to :book

  enum :status, { running: "running", stopped: "stopped", failed: "failed", done: "done" }, validate: true

  # Starts, or goes on where it stopped. Safe to repeat.
  def self.start(audiobook)
    alignment = create_or_find_by!(audiobook:) { _1.assign_attributes(book: audiobook.book, status: :stopped) }
    started = where(id: alignment.id).where("status NOT IN ('running', 'done') OR (status = 'running' AND MAX(updated_at, COALESCE(retry_at, updated_at)) < ?)", LOST_AFTER.ago)
                                     .update_all(status: "running", attempts: 0, retry_at: nil, error_code: nil, updated_at: Time.current)
    AudiobookAlignmentJob.perform_later(audiobook.book) if started.positive?
    alignment.reload
  end

  # Seconds of work for an audiobook that was not started, at the pace of those done on this server. Without any, from a
  # graphics card to a small processor: [ shortest, longest ].
  def self.expected_seconds(audiobook)
    pace = where("listened > 0").pick(Arel.sql("SUM(seconds_spent) / SUM(listened)"))
    pace ? [ pace * audiobook.duration ] : [ audiobook.duration / 30, audiobook.duration ]
  end

  def error_reason
    I18n.t("audiobooks.alignment_errors.#{error_code}") if error_code
  end

  def stop = self.class.where(id:, status: "running").update_all(status: "stopped", updated_at: Time.current)

  def lost? = running? && [ updated_at, retry_at ].compact.max < LOST_AFTER.ago
  def working? = running? && !lost?

  def share = done? ? 1.0 : (listened / audiobook.duration).clamp(0.0, 1.0)

  # Seconds left at the pace measured so far, nil before the first piece.
  def seconds_left = listened.positive? ? (audiobook.duration - listened) * seconds_spent / listened : nil
end
