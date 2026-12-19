class CreateSavedFilters < ActiveRecord::Migration[8.1]
  def change
    create_table :saved_filters do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.string :name, null: false, limit: 100
      t.json :params, null: false, default: {}

      t.timestamps
    end
    add_index :saved_filters, %i[ user_id name ], unique: true
  end
end
