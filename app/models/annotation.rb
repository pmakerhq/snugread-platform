# A highlight of a reflowable book with an optional note, per user. The locator is a Readium Locator whose
# `locations.cfi` is a CFI range, with the selected text and its context under `text` (docs/decisions/0001-web-reader.md, 4.4).
# == Schema Information
#
# Table name: annotations
#
#  id         :integer          not null, primary key
#  color      :string           default("yellow"), not null
#  locator    :json             not null
#  note       :text
#  text       :text             not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  book_id    :integer          not null
#  user_id    :integer          not null
#
# Indexes
#
#  index_annotations_on_book_id              (book_id)
#  index_annotations_on_user_id_and_book_id  (user_id,book_id)
#
# Foreign Keys
#
#  book_id  (book_id => books.id) ON DELETE => cascade
#  user_id  (user_id => users.id)
#
class Annotation < ApplicationRecord
  MAX_TEXT_LENGTH = 5_000
  MAX_NOTE_LENGTH = 10_000
  MAX_LOCATOR_BYTES = 10.kilobytes

  belongs_to :user
  belongs_to :book

  enum :color, { yellow: "yellow", green: "green", blue: "blue", pink: "pink" }, validate: true

  # An excerpt longer than the limit is cut: the locator still covers the whole range.
  before_validation { self.text = text.to_s.strip.first(MAX_TEXT_LENGTH) if text }

  validates :text, presence: true
  validates :note, length: { maximum: MAX_NOTE_LENGTH }
  validate :locator_shape
  validate :reflowable_book

  # Reading order: position in the whole book, then creation.
  scope :in_reading_order, -> { order(Arel.sql("COALESCE(json_extract(annotations.locator, '$.locations.totalProgression'), 0)"), :id) }

  def chapter = locator.is_a?(Hash) ? locator["title"].presence : nil
  def cfi = locator.is_a?(Hash) ? locator.dig("locations", "cfi") : nil

  private
    def locator_shape
      unless locator.is_a?(Hash)
        errors.add(:locator, :not_an_object)
        return
      end
      errors.add(:locator, :missing_range) unless cfi.is_a?(String) && cfi.start_with?("epubcfi(")
      errors.add(:locator, :too_large) if locator.to_json.bytesize > MAX_LOCATOR_BYTES
    end

    def reflowable_book
      errors.add(:book, :not_reflowable) if book && !book.reflowable?
    end
end
