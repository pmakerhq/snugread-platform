# A place a user marked in a book, stored as a Readium Locator like reading progress so that every
# reader (reflowable, PDF, comics) can open it. Private to its owner.
# == Schema Information
#
# Table name: bookmarks
#
#  id         :integer          not null, primary key
#  label      :string(200)
#  locator    :json             not null
#  uuid       :string(36)
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  book_id    :integer          not null
#  user_id    :integer          not null
#
# Indexes
#
#  index_bookmarks_on_book_id                             (book_id)
#  index_bookmarks_on_user_id_and_book_id_and_created_at  (user_id,book_id,created_at)
#  index_bookmarks_on_user_id_and_updated_at              (user_id,updated_at)
#  index_bookmarks_on_user_id_and_uuid                    (user_id,uuid) UNIQUE
#
# Foreign Keys
#
#  book_id  (book_id => books.id) ON DELETE => cascade
#  user_id  (user_id => users.id)
#
class Bookmark < ApplicationRecord
  include Syncable
  include ClientCreated
  include LimitedInDemo

  MAX_LABEL_LENGTH = 200

  belongs_to :user
  belongs_to :book

  before_validation :apply_default_label

  validates :label, length: { maximum: MAX_LABEL_LENGTH }
  validates :locator, locator: true

  scope :in_reading_order, -> {
    order(Arel.sql("COALESCE(json_extract(bookmarks.locator, '$.locations.totalProgression'), 0)"), :created_at)
  }

  # Bookmarks this place. A place already bookmarked, or a create sent again, returns the existing bookmark.
  def self.place!(user:, book:, locator:, label: nil, uuid: nil, created_at: nil)
    bookmarks = user.bookmarks
    (bookmarks.find_by(uuid: uuid) if uuid.present?) ||
      bookmarks.where(book: book).in_reading_order.detect { |bookmark| bookmark.same_place?(locator) } ||
      bookmarks.create_once!(uuid: uuid, book: book, locator: locator, label: label, created_at: created_at)
  end

  # Chapter title, else "Page N" (PDF, comics), else "N%" of the book.
  def self.default_label_for(locator)
    return unless locator.is_a?(Hash)

    locations = locator["locations"].is_a?(Hash) ? locator["locations"] : {}
    title = locator["title"].to_s.squish
    return title.truncate(MAX_LABEL_LENGTH) if title.present?
    return I18n.t("bookmarks.default_label.page", number: locations["position"]) if locations["cfi"].blank? && locations["position"].is_a?(Integer)
    return I18n.t("bookmarks.default_label.percent", percent: (locations["totalProgression"] * 100).round) if locations["totalProgression"].is_a?(Numeric)

    I18n.t("bookmarks.default_label.fallback")
  end

  # Same page as another locator: the same CFI, else (page-based books) the same position.
  def same_place?(other)
    return false unless locator.is_a?(Hash) && other.is_a?(Hash)

    mine, theirs = [ locator["locations"], other["locations"] ].map { |locations| locations.is_a?(Hash) ? locations : {} }
    return mine["cfi"] == theirs["cfi"] if mine["cfi"].present? || theirs["cfi"].present?

    mine["position"].present? && mine["position"] == theirs["position"] && locator["href"] == other["href"]
  end

  private
    def apply_default_label
      self.label = label.to_s.strip.presence ||
        I18n.with_locale(user&.locale.presence || I18n.locale) { self.class.default_label_for(locator) }
    end
end
