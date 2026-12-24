class CreateRecaps < ActiveRecord::Migration[8.1]
  def change
    create_table :recaps do |t|
      t.references :book, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :user, foreign_key: { on_delete: :cascade }
      t.string :digest, null: false, limit: 64
      t.text :chapter
      t.text :story
      t.timestamps

      t.index %i[ book_id digest ], unique: true
    end
  end
end
