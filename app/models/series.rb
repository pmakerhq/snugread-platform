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
#
class Series < ApplicationRecord
  include NormalizedName

  has_many :books, -> { order(:series_position) }, dependent: :nullify

  # Renames show in the book payload: clients must see the books as changed.
  after_update_commit { books.touch_all }

  before_validation { self.sort_name = SortName.title(name) if sort_name.blank? }
  validates :sort_name, presence: true
end
