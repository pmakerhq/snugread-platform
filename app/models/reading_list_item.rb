# == Schema Information
#
# Table name: reading_list_items
#
#  id              :integer          not null, primary key
#  position        :integer          not null
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  book_id         :integer          not null
#  reading_list_id :integer          not null
#
# Indexes
#
#  index_reading_list_items_on_book_id                       (book_id)
#  index_reading_list_items_on_reading_list_id_and_book_id   (reading_list_id,book_id) UNIQUE
#  index_reading_list_items_on_reading_list_id_and_position  (reading_list_id,position)
#
# Foreign Keys
#
#  book_id          (book_id => books.id) ON DELETE => cascade
#  reading_list_id  (reading_list_id => reading_lists.id) ON DELETE => cascade
#
class ReadingListItem < ApplicationRecord
  # Touched so that clients syncing reading lists see the change of books or of order.
  belongs_to :reading_list, counter_cache: true, touch: true
  belongs_to :book

  # Positions stay contiguous (1..n) per list on insert, move and destroy.
  positioned on: :reading_list

  validates :book_id, uniqueness: { scope: :reading_list_id }
end
