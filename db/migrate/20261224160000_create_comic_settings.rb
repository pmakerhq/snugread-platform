class CreateComicSettings < ActiveRecord::Migration[8.1]
  def change
    create_table :comic_settings do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :series, foreign_key: { on_delete: :cascade }
      t.references :book, foreign_key: { on_delete: :cascade }
      t.string :direction
      t.string :layout
      t.json :standalone_pages, null: false, default: []
      t.timestamps

      t.index %i[ user_id series_id ], unique: true
      t.index %i[ user_id book_id ], unique: true
      t.check_constraint "(series_id IS NULL) <> (book_id IS NULL)", name: "comic_settings_series_or_book"
    end
  end
end
