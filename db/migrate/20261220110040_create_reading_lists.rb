class CreateReadingLists < ActiveRecord::Migration[8.1]
  def change
    create_table :reading_lists do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.string :name, null: false, limit: 100
      t.text :description
      t.integer :reading_list_items_count, null: false, default: 0

      t.timestamps
    end
    add_index :reading_lists, %i[ user_id name ], unique: true
  end
end
