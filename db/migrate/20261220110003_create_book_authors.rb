class CreateBookAuthors < ActiveRecord::Migration[8.1]
  def change
    create_table :book_authors do |t|
      t.references :book, null: false, foreign_key: true
      t.references :author, null: false, foreign_key: true
      t.string :role, null: false, default: "author"
      t.integer :position, null: false, default: 0
      t.timestamps
    end
    add_index :book_authors, [ :book_id, :author_id, :role ], unique: true
  end
end
