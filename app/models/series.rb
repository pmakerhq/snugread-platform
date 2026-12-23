# == Schema Information
#
# Table name: series
#
#  id              :integer          not null, primary key
#  name            :string           not null
#  normalized_name :string           not null
#  sort_name       :string           not null
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#
# Indexes
#
#  index_series_on_normalized_name  (normalized_name) UNIQUE
#  index_series_on_sort_name        (sort_name)
#
class Series < ApplicationRecord
  include NormalizedName

  has_many :books, -> { order(:series_position) }, dependent: :nullify

  # Renames show in the book payload: clients must see the books as changed.
  after_update_commit { books.touch_all }

  scope :browsable, -> { where(id: Book.browsable.where.not(series_id: nil).select(:series_id)) }

  # { series_id => browsable book count } for a page of series.
  def self.book_counts(ids) = Book.browsable.where(series_id: ids).group(:series_id).count

  # The first browsable volume of each series, whose cover stands for the series.
  def self.first_volumes(ids)
    ranked = Book.browsable.where(series_id: ids).select(
      "books.id, ROW_NUMBER() OVER (PARTITION BY books.series_id ORDER BY " \
      "books.series_position IS NULL, books.series_position, books.sort_title COLLATE NOCASE, books.id) AS volume_rank"
    )
    Book.where(id: Book.unscoped.from(ranked, :ranked).where("ranked.volume_rank = 1").select("ranked.id"))
  end

  before_validation { self.sort_name = SortName.title(name) if sort_name.blank? }
  validates :sort_name, presence: true
end
