# A highlight of a reflowable book with an optional note, per user. The locator is a Readium Locator with the selected
# text and its context under `text`: every reader finds the highlight by these words (docs/decisions/0004-text-anchor.md).
# The web reader also writes a CFI range in `locations.cfi`; native clients have no CFI and send `href` and
# `locations.progression`.
# == Schema Information
#
# Table name: annotations
#
#  id          :integer          not null, primary key
#  color       :string           default("yellow"), not null
#  locator     :json             not null
#  note        :text
#  share_token :string(22)
#  text        :text             not null
#  uuid        :string(36)
#  created_at  :datetime         not null
#  updated_at  :datetime         not null
#  book_id     :integer          not null
#  user_id     :integer          not null
#
# Indexes
#
#  index_annotations_on_book_id                 (book_id)
#  index_annotations_on_share_token             (share_token) UNIQUE
#  index_annotations_on_user_id_and_book_id     (user_id,book_id)
#  index_annotations_on_user_id_and_updated_at  (user_id,updated_at)
#  index_annotations_on_user_id_and_uuid        (user_id,uuid) UNIQUE
#
# Foreign Keys
#
#  book_id  (book_id => books.id) ON DELETE => cascade
#  user_id  (user_id => users.id)
#
class Annotation < ApplicationRecord
  include Syncable
  include ClientCreated
  include LimitedInDemo

  MAX_TEXT_LENGTH = 5_000
  MAX_NOTE_LENGTH = 10_000
  MAX_LOCATOR_BYTES = 32.kilobytes # holds the whole excerpt, in any script

  belongs_to :user
  belongs_to :book
  has_one :highlight_return # deleted by the database

  enum :color, { yellow: "yellow", green: "green", blue: "blue", pink: "pink" }, validate: true

  normalizes :note, with: ->(note) { note.presence }

  # An excerpt longer than the limit is cut: the locator still covers the whole range.
  before_validation { self.text = text.to_s.strip.first(MAX_TEXT_LENGTH) if text }
  before_validation :complete_quote, on: :create
  # A shared note that is emptied is not shared any more, whatever is written there later.
  before_validation { self.share_token = nil if note.blank? && !share_token_changed? }

  validates :text, presence: true
  validates :note, length: { maximum: MAX_NOTE_LENGTH }
  validate :locator_shape
  validate :reflowable_book
  validate :shareable, if: -> { share_token? && share_token_changed? }

  after_save -> { AnnotationSearchEntry.replace(self) }, if: -> { saved_change_to_text? || saved_change_to_note? }
  after_destroy -> { AnnotationSearchEntry.delete_for(id) }
  after_commit -> { SharedNoteJob.perform_later(book_id, user_id, locator, text) }, if: :sharing_changed?

  scope :shared, -> { where.not(share_token: nil) }
  # Reading order: position in the whole book, then creation.
  scope :in_reading_order, -> { order(Arel.sql("COALESCE(json_extract(annotations.locator, '$.locations.totalProgression'), 0)"), :id) }

  def chapter = locator.is_a?(Hash) ? locator["title"].presence : nil
  def cfi = locations["cfi"]

  # The note about to be saved replaces `seen`, the note its author was looking at. If the stored one changed since, it is
  # someone's text too (the same user, on another device): it stays above the new one. Sent twice, it changes nothing.
  def keep_both_notes(seen)
    stored = note_in_database
    return if note.nil? || stored.nil? || stored == seen.presence || note.include?(stored)

    self.note = stored.include?(note) ? stored : "#{stored}\n\n#{note}"
  end

  # Private unless the author shares it. Other readers get it through SharedNotes, once they have read past it.
  def shared? = share_token.present?
  alias_method :shared, :shared?

  def shared=(value)
    value = ActiveModel::Type::Boolean.new.cast(value)
    self.share_token = value ? share_token || SecureRandom.urlsafe_base64(16) : nil
  end

  private
    def shareable
      return errors.add(:shared, :demo) if Demo.enabled?

      errors.add(:shared, :note_missing) if note.blank?
      errors.add(:shared, :name_missing) if user&.name.blank?
    end

    def sharing_changed?
      return shared? if destroyed?

      saved_change_to_share_token? || (shared? && (saved_change_to_note? || saved_change_to_text?))
    end

    def locations = locator.is_a?(Hash) && locator["locations"].is_a?(Hash) ? locator["locations"] : {}

    # A reader page kept on a device can be older than 0004, whose web reader sends the whole quote: it cuts the quote at
    # 1,000 characters. Complete it, as the CompleteHighlightQuotes migration did.
    def complete_quote
      words = locator["text"] if locator.is_a?(Hash)
      return unless cfi.present? && words.is_a?(Hash) && words["highlight"].is_a?(String)

      quote = words["highlight"].lstrip
      self.locator = locator.merge("text" => words.merge("highlight" => text)) if quote.present? && quote.length < text.to_s.length && text.start_with?(quote)
    end

    # A CFI range, or without any CFI the place inside a resource.
    def located?
      return cfi.is_a?(String) && cfi.start_with?("epubcfi(") if cfi.present?

      locator["href"].present? && locations["progression"].is_a?(Numeric)
    end

    def locator_shape
      unless locator.is_a?(Hash)
        errors.add(:locator, :not_an_object)
        return
      end
      errors.add(:locator, :missing_range) unless located?
      errors.add(:locator, :too_large) if locator.to_json.bytesize > MAX_LOCATOR_BYTES
    end

    def reflowable_book
      errors.add(:book, :not_reflowable) if book && !book.reflowable?
    end
end
