# What search by meaning and the map know of a book (BookMeaning, MeaningVector). Everything here can be computed again.
class CreateBookMeanings < ActiveRecord::Migration[8.1]
  def change
    create_table :book_meanings do |t|
      t.references :book, null: false, foreign_key: { on_delete: :cascade }, index: { unique: true }
      t.string :embed_model, null: false
      t.integer :sections_read, null: false, default: 0
      t.references :map_area, foreign_key: { on_delete: :nullify }
      t.float :map_distance
      t.timestamps
    end

    create_table :meaning_vectors do |t|
      t.references :book_meaning, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :kind, null: false
      t.integer :section
      t.integer :text_offset, null: false, default: 0
      t.integer :characters, null: false, default: 0
      t.binary :vector, null: false

      t.index %i[ book_meaning_id kind text_offset ], unique: true
      t.index :kind
    end
  end
end
