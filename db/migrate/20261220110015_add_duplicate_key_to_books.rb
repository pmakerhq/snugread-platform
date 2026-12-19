class AddDuplicateKeyToBooks < ActiveRecord::Migration[8.1]
  def change
    add_column :books, :duplicate_key, :string
    add_index :books, :duplicate_key
  end
end
