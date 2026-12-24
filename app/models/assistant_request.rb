# What a user asked the reading assistant about a book: the story so far (name is empty; the recaps themselves are
# shared, see Recap) or who a character is (name, with the answer here). One row for each, whatever the number of
# devices asking. ReadingAssistantJob does the work, one call to the model at a time.
# == Schema Information
#
# Table name: assistant_requests
#
#  id              :integer          not null, primary key
#  answer          :text
#  attempts        :integer          default(0), not null
#  name            :string           default(""), not null
#  read_characters :integer
#  read_digest     :string(64)
#  retry_at        :datetime
#  status          :string           not null
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  book_id         :integer          not null
#  user_id         :integer          not null
#
# Indexes
#
#  index_assistant_requests_on_book_id                       (book_id)
#  index_assistant_requests_on_user_id_and_book_id_and_name  (user_id,book_id,name) UNIQUE
#
# Foreign Keys
#
#  book_id  (book_id => books.id) ON DELETE => cascade
#  user_id  (user_id => users.id) ON DELETE => cascade
#
class AssistantRequest < ApplicationRecord
  # A pending request untouched for this long was lost (killed worker): the next one starts again.
  LOST_AFTER = 30.minutes
  ATTEMPTS = 3
  MAX_NAME_LENGTH = 80

  belongs_to :user
  belongs_to :book

  # failed: the model gave nothing usable. unavailable: it could not be reached, several times.
  enum :status, { pending: "pending", ready: "ready", failed: "failed", unavailable: "unavailable" }, validate: true

  validates :name, length: { maximum: MAX_NAME_LENGTH }

  # Starts the work unless it is already under way. Safe to repeat, from two devices at once too.
  def self.ask(user:, book:, name: "")
    request = create_or_find_by!(user:, book:, name:) { _1.status = :ready }
    started = where(id: request.id).where("status <> 'pending' OR MAX(updated_at, COALESCE(retry_at, updated_at)) < ?", LOST_AFTER.ago)
                                   .update_all(status: :pending, attempts: 0, retry_at: nil, updated_at: Time.current)
    ReadingAssistantJob.perform_later(request) if started.positive?
    request.reload
  end

  def recap? = name.empty?

  # Being worked on, and not lost.
  def waiting? = pending? && [ updated_at, retry_at ].compact.max > LOST_AFTER.ago

  # The last try gave nothing, for one reason or the other.
  def gave_up? = failed? || unavailable?

  # One call to the model. Returns whether there is more to do.
  def advance
    return ReadingAssistant::Recaps.new(book:, user:).advance if recap?

    characters = Books::Characters.new(book:, user:)
    passages = characters.passages(name).map(&:text)
    if passages.any?
      read = characters.text
      answer = ReadingAssistant::Portrait.call(book:, name:, passages:, read:)
      assign_attributes(answer:, read_characters: read.length, read_digest: Digest::SHA256.hexdigest(read))
    end
    false
  end

  # Whether the answer was made from text the user has read: not after they went back, or when the text changed.
  def covered_by?(read)
    answer.present? && read.length >= read_characters && Digest::SHA256.hexdigest(read.first(read_characters)) == read_digest
  end
end
