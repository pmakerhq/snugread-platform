# Book grids sort by "lower(sort_title), id": indexes on that expression let SQLite read a page straight
# from the index instead of sorting every book (10,000 books: about 20 ms down to 1 ms). An expression,
# not a COLLATE NOCASE column, so that schema.rb keeps it.
class IndexBooksByTitleOrder < ActiveRecord::Migration[8.1]
  def change
    remove_index :books, [ :library_id, :removed_at, :sort_title ], name: "index_books_on_library_id_and_removed_at_and_sort_title"
    add_index :books, "library_id, removed_at, lower(sort_title), id", name: "index_books_on_library_and_title_order"
    add_index :books, "removed_at, lower(sort_title), id", name: "index_books_on_title_order"
  end
end
