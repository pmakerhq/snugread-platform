class AddImageOnlyToBooks < ActiveRecord::Migration[8.1]
  def change
    # SQLite adds a column with a constant default without rewriting the table.
    safety_assured { add_column :books, :image_only, :boolean, default: false, null: false }
  end
end
