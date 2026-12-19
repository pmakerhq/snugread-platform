# == Schema Information
#
# Table name: authors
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
#  index_authors_on_normalized_name  (normalized_name) UNIQUE
#
class Author < ApplicationRecord
  include NormalizedName

  has_many :book_authors, dependent: :destroy
  has_many :books, through: :book_authors

  # Renames show in the book payload: clients must see the books as changed.
  after_update_commit { books.touch_all }

  before_validation { self.sort_name = SortName.person(name) if sort_name.blank? }
  validates :sort_name, presence: true
end
