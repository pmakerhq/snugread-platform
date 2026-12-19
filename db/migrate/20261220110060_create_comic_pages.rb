class CreateComicPages < ActiveRecord::Migration[8.1]
  def change
    create_table :comic_pages do |t|
      t.references :book, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.integer :position, null: false
      t.string :entry_name, null: false
      t.string :sha256, limit: 64, null: false
      t.string :dhash, limit: 16, null: false
      t.boolean :uniform, null: false, default: false
      t.boolean :repeated_in_book, null: false, default: false
      t.timestamps
    end
    add_index :comic_pages, %i[book_id position], unique: true
    add_index :comic_pages, :dhash
    add_index :comic_pages, :sha256
  end
end
