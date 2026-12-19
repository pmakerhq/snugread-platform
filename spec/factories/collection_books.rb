# == Schema Information
#
# Table name: collection_books
#
#  id            :integer          not null, primary key
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#  book_id       :integer          not null
#  collection_id :integer          not null
#
# Indexes
#
#  index_collection_books_on_book_id                    (book_id)
#  index_collection_books_on_collection_id              (collection_id)
#  index_collection_books_on_collection_id_and_book_id  (collection_id,book_id) UNIQUE
#
# Foreign Keys
#
#  book_id        (book_id => books.id) ON DELETE => cascade
#  collection_id  (collection_id => collections.id) ON DELETE => cascade
#
FactoryBot.define do
  factory :collection_book do
    collection
    book
  end
end
