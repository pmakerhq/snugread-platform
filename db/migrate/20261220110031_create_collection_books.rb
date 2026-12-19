class CreateCollectionBooks < ActiveRecord::Migration[8.1]
  def change
    create_table :collection_books do |t|
      t.references :collection, null: false, foreign_key: { on_delete: :cascade }
      t.references :book, null: false, foreign_key: { on_delete: :cascade }

      t.timestamps
    end
    add_index :collection_books, %i[ collection_id book_id ], unique: true
  end
end
