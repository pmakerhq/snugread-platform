class CreateBookSections < ActiveRecord::Migration[8.1]
  def change
    create_table :book_sections do |t|
      t.references :book, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.integer :position, null: false
      t.string :href, null: false
      t.string :title
      t.float :start_fraction, null: false
      t.float :end_fraction, null: false
      t.integer :text_offset, null: false
      t.integer :characters, null: false
    end
    add_index :book_sections, %i[ book_id position ], unique: true
  end
end
