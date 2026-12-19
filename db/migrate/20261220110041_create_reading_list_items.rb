class CreateReadingListItems < ActiveRecord::Migration[8.1]
  def change
    create_table :reading_list_items do |t|
      t.references :reading_list, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :book, null: false, foreign_key: { on_delete: :cascade }
      t.integer :position, null: false

      t.timestamps
    end
    add_index :reading_list_items, %i[ reading_list_id book_id ], unique: true
    add_index :reading_list_items, %i[ reading_list_id position ]
  end
end
