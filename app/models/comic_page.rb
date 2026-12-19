# One image page of a CBZ/CBR archive with its exact (sha256) and perceptual (dhash, hex) hashes.
# Rows are rebuilt by ComicPageHashJob; the archive itself is never touched.
# == Schema Information
#
# Table name: comic_pages
#
#  id               :integer          not null, primary key
#  dhash            :string(16)       not null
#  entry_name       :string           not null
#  position         :integer          not null
#  repeated_in_book :boolean          default(FALSE), not null
#  sha256           :string(64)       not null
#  uniform          :boolean          default(FALSE), not null
#  created_at       :datetime         not null
#  updated_at       :datetime         not null
#  book_id          :integer          not null
#
# Indexes
#
#  index_comic_pages_on_book_id_and_position  (book_id,position) UNIQUE
#  index_comic_pages_on_dhash                 (dhash)
#  index_comic_pages_on_sha256                (sha256)
#
# Foreign Keys
#
#  book_id  (book_id => books.id) ON DELETE => cascade
#
class ComicPage < ApplicationRecord
  belongs_to :book

  # { dhash => number of distinct volumes } for hashes shared by at least `minimum` volumes of a series.
  # Computed at read time so it follows volumes being added or removed.
  def self.recurring_in_series(series_id, minimum: 3)
    joins(:book).where(books: { series_id:, removed_at: nil }, uniform: false)
                .group(:dhash).having("COUNT(DISTINCT comic_pages.book_id) >= ?", minimum)
                .count("DISTINCT comic_pages.book_id")
  end
end
