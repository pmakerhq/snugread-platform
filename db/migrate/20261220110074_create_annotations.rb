class CreateAnnotations < ActiveRecord::Migration[8.1]
  def change
    create_table :annotations do |t|
      t.references :user, null: false, foreign_key: true, index: false
      t.references :book, null: false, foreign_key: { on_delete: :cascade }
      t.json :locator, null: false
      t.text :text, null: false
      t.string :color, null: false, default: "yellow"
      t.text :note
      t.timestamps
    end
    add_index :annotations, %i[ user_id book_id ]
  end
end
