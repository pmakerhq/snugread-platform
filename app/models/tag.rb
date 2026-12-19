# == Schema Information
#
# Table name: tags
#
#  id              :integer          not null, primary key
#  name            :string           not null
#  normalized_name :string           not null
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#
# Indexes
#
#  index_tags_on_normalized_name  (normalized_name) UNIQUE
#
class Tag < ApplicationRecord
  include NormalizedName

  has_many :book_tags, dependent: :destroy
  has_many :books, through: :book_tags

  # Renames show in the book payload: clients must see the books as changed.
  after_update_commit { books.touch_all }
end
