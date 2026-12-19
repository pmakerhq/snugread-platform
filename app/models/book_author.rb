# == Schema Information
#
# Table name: book_authors
#
#  id         :integer          not null, primary key
#  position   :integer          default(0), not null
#  role       :string           default("author"), not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  author_id  :integer          not null
#  book_id    :integer          not null
#
# Indexes
#
#  index_book_authors_on_author_id                       (author_id)
#  index_book_authors_on_author_id_and_book_id           (author_id,book_id)
#  index_book_authors_on_book_id                         (book_id)
#  index_book_authors_on_book_id_and_author_id_and_role  (book_id,author_id,role) UNIQUE
#
# Foreign Keys
#
#  author_id  (author_id => authors.id)
#  book_id    (book_id => books.id)
#
class BookAuthor < ApplicationRecord
  belongs_to :book, touch: true
  belongs_to :author

  validates :role, presence: true
end
