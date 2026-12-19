class CreateBookmarks < ActiveRecord::Migration[8.1]
  def change
    create_table :bookmarks do |t|
      t.references :user, null: false, foreign_key: true, index: false
      t.references :book, null: false, foreign_key: { on_delete: :cascade }
      t.json :locator, null: false
      t.string :label, limit: 200

      t.timestamps
    end
    add_index :bookmarks, %i[ user_id book_id created_at ]
  end
end
