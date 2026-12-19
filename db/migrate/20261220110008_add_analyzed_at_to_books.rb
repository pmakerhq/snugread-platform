class AddAnalyzedAtToBooks < ActiveRecord::Migration[8.1]
  def change
    add_column :books, :analyzed_at, :datetime
    add_index :books, [ :status, :library_id ]
  end
end
