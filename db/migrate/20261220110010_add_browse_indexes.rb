class AddBrowseIndexes < ActiveRecord::Migration[8.1]
  def change
    add_index :books, [ :library_id, :removed_at, :sort_title ]
    add_index :books, [ :series_id, :series_position ]
    add_index :books, [ :library_id, :created_at ]
    add_index :series, :sort_name
    add_index :authors, :sort_name
    add_index :book_authors, [ :author_id, :book_id ]
  end
end
