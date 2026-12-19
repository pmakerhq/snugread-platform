# A private, ordered list of books owned by one user: a saga order, a club schedule, a queue.
# == Schema Information
#
# Table name: reading_lists
#
#  id                       :integer          not null, primary key
#  description              :text
#  name                     :string(100)      not null
#  reading_list_items_count :integer          default(0), not null
#  created_at               :datetime         not null
#  updated_at               :datetime         not null
#  user_id                  :integer          not null
#
# Indexes
#
#  index_reading_lists_on_user_id           (user_id)
#  index_reading_lists_on_user_id_and_name  (user_id,name) UNIQUE
#
# Foreign Keys
#
#  user_id  (user_id => users.id) ON DELETE => cascade
#
class ReadingList < ApplicationRecord
  belongs_to :user
  has_many :reading_list_items, -> { order(:position) }, dependent: :delete_all
  has_many :books, through: :reading_list_items

  normalizes :name, with: ->(name) { name.to_s.strip }

  validates :name, presence: true, length: { maximum: 100 }, uniqueness: { scope: :user_id, case_sensitive: false }

  # Idempotent: adding a book twice keeps one row. New items go to the end.
  def add(book)
    reading_list_items.find_or_create_by!(book: book)
  rescue ActiveRecord::RecordNotUnique
    reading_list_items.find_by!(book: book)
  end

  # The item following the book's own, skipping books the library no longer lists.
  # ponytail: no read-status filter until read status (#38) exists.
  def next_after(book)
    current = reading_list_items.find_by(book: book)
    return unless current

    reading_list_items.where(position: (current.position + 1)..).joins(:book).merge(Book.browsable).includes(:book).first
  end
end
