# The trace of a book deleted for good (its trash entry was purged, its library was deleted), so that clients syncing
# incrementally learn about it. Neither the book nor its library exist anymore: the ids have no foreign key.
# ponytail: never pruned, one small row per deleted book; prune with a "sync again from scratch" answer if it grows.
# == Schema Information
#
# Table name: book_deletions
#
#  id         :integer          not null, primary key
#  deleted_at :datetime         not null
#  book_id    :bigint           not null
#  library_id :bigint           not null
#
# Indexes
#
#  index_book_deletions_on_book_id     (book_id) UNIQUE
#  index_book_deletions_on_deleted_at  (deleted_at)
#
class BookDeletion < ApplicationRecord
  # Rows with the columns of books, as Book.changed_since lists them. The casts give both sides the same types: without
  # them SQLite sorts every changed book again for each page instead of reading the indexes in order.
  def self.as_books_since(time)
    values = { "id" => "book_id", "library_id" => "library_id", "removed_at" => "deleted_at", "updated_at" => "deleted_at" }
    where(arel_table[:deleted_at].gt(time)).select(*Book.columns.map { |column| "#{values.fetch(column.name, "CAST(NULL AS #{column.sql_type})")} AS #{column.name}" })
  end
end
