# One row per browsable book, rowid = books.id. Regular (not contentless) so snippet() and highlight() work.
class CreateBookSearchEntries < ActiveRecord::Migration[8.1]
  def change
    create_virtual_table :book_search_entries, :fts5, [
      "title", "authors", "series", "description", "subjects", "body",
      "book_id UNINDEXED",
      "tokenize='unicode61 remove_diacritics 2'"
    ]
  end
end
