class CreateCollections < ActiveRecord::Migration[8.1]
  def change
    create_table :collections do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.string :name, null: false, limit: 100
      t.text :description
      t.integer :collection_books_count, null: false, default: 0

      t.timestamps
    end
    add_index :collections, %i[ user_id name ], unique: true
  end
end
