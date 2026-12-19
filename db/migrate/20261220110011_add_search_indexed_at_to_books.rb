class AddSearchIndexedAtToBooks < ActiveRecord::Migration[8.1]
  def change
    add_column :books, :search_indexed_at, :datetime
  end
end
