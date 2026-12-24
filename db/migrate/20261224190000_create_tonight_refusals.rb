class CreateTonightRefusals < ActiveRecord::Migration[8.1]
  def change
    create_table :tonight_refusals do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :book, null: false, foreign_key: { on_delete: :cascade }
      t.datetime :expires_at, null: false
      t.timestamps

      t.index %i[ user_id book_id ], unique: true
    end
  end
end
