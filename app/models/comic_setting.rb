# How a user reads the comics of a series, or one comic: direction and layout belong to the series (to the book when it
# has none), the pages that stand alone in the two-page layout belong to the scan, so always to the book.
# == Schema Information
#
# Table name: comic_settings
#
#  id               :integer          not null, primary key
#  direction        :string
#  layout           :string
#  standalone_pages :json             not null
#  created_at       :datetime         not null
#  updated_at       :datetime         not null
#  book_id          :integer
#  series_id        :integer
#  user_id          :integer          not null
#
# Indexes
#
#  index_comic_settings_on_book_id                (book_id)
#  index_comic_settings_on_series_id              (series_id)
#  index_comic_settings_on_user_id_and_book_id    (user_id,book_id) UNIQUE
#  index_comic_settings_on_user_id_and_series_id  (user_id,series_id) UNIQUE
#
# Foreign Keys
#
#  book_id    (book_id => books.id) ON DELETE => cascade
#  series_id  (series_id => series.id) ON DELETE => cascade
#  user_id    (user_id => users.id) ON DELETE => cascade
#
class ComicSetting < ApplicationRecord
  DIRECTIONS = %w[ ltr rtl ].freeze
  LAYOUTS = %w[ single double scroll ].freeze
  MAX_STANDALONE_PAGES = 500

  belongs_to :user
  belongs_to :series, optional: true
  belongs_to :book, optional: true

  normalizes :standalone_pages, with: ->(pages) { pages.is_a?(Array) && pages.all?(Integer) ? pages.uniq.sort : pages }

  validates :direction, inclusion: { in: DIRECTIONS }, allow_nil: true
  validates :layout, inclusion: { in: LAYOUTS }, allow_nil: true
  validate :standalone_pages_are_page_numbers

  # What applies when this user opens this book. The direction falls back to the one the file declares.
  def self.for(user:, book:)
    own = user.comic_settings.find_by(book: book)
    shared = user.comic_settings.find_by(series_id: book.series_id) if book.series_id
    {
      direction: shared&.direction || own&.direction || (Comics::Archive.right_to_left?(book) ? "rtl" : "ltr"),
      layout: shared&.layout || own&.layout || "single",
      standalone_pages: own&.standalone_pages || []
    }
  end

  # Nil leaves a setting as it is.
  def self.save_for!(user:, book:, direction: nil, layout: nil, standalone_pages: nil)
    transaction do
      store!(user, book.series_id ? { series_id: book.series_id } : { book_id: book.id }, { direction:, layout: }.compact)
      store!(user, { book_id: book.id }, { standalone_pages: }.compact)
    end
  end

  # Concurrent writers (two devices) meet on the unique index; the last write wins.
  def self.store!(user, owner, attributes)
    return if attributes.empty?

    record = user.comic_settings.create_or_find_by!(owner) { |new_record| new_record.assign_attributes(attributes) }
    record.update!(attributes) unless record.previously_new_record?
  end
  private_class_method :store!

  private
    def standalone_pages_are_page_numbers
      pages = standalone_pages
      return if pages.is_a?(Array) && pages.size <= MAX_STANDALONE_PAGES &&
                pages.all? { |page| page.is_a?(Integer) && page.between?(1, Extractors::ComicArchive::MAX_ENTRIES) }

      errors.add(:standalone_pages, :invalid)
    end
end
