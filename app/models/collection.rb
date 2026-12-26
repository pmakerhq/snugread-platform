# A private group of books owned by one user. The books are in the order they were added; the web sorts them itself.
# == Schema Information
#
# Table name: collections
#
#  id                     :integer          not null, primary key
#  collection_books_count :integer          default(0), not null
#  description            :text
#  name                   :string(100)      not null
#  uuid                   :string(36)
#  created_at             :datetime         not null
#  updated_at             :datetime         not null
#  user_id                :integer          not null
#
# Indexes
#
#  index_collections_on_user_id                 (user_id)
#  index_collections_on_user_id_and_name        (user_id,name) UNIQUE
#  index_collections_on_user_id_and_updated_at  (user_id,updated_at)
#  index_collections_on_user_id_and_uuid        (user_id,uuid) UNIQUE
#
# Foreign Keys
#
#  user_id  (user_id => users.id) ON DELETE => cascade
#
class Collection < ApplicationRecord
  include Syncable
  include ClientCreated
  include LimitedInDemo

  belongs_to :user
  has_many :collection_books, -> { order(:id) }, dependent: :delete_all
  has_many :books, through: :collection_books

  normalizes :name, with: ->(name) { name.to_s.strip }

  validates :name, presence: true, length: { maximum: 100 }, uniqueness: { scope: :user_id, case_sensitive: false }
  validates :description, length: { maximum: 5_000 }, if: :description_changed?

  SORTS = {
    "added" => "collection_books.created_at DESC, books.id DESC",
    "title" => Book::SORTS.fetch("title")
  }.freeze

  # Books the library still lists, in the requested order. Removed books keep their row but stay hidden.
  def browsable_books(sort = "added")
    books.browsable.reorder(Arel.sql(SORTS.fetch(sort.to_s, SORTS["added"])))
  end

  # Idempotent: adding a book twice keeps one row.
  def add(book)
    collection_books.find_or_create_by!(book: book)
  rescue ActiveRecord::RecordNotUnique
    collection_books.find_by!(book: book)
  end
end
