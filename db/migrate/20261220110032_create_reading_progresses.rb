class CreateReadingProgresses < ActiveRecord::Migration[8.1]
  def change
    create_table :reading_progresses do |t|
      t.references :user, null: false, foreign_key: true
      t.references :book, null: false, foreign_key: { on_delete: :cascade }
      t.json :locator, null: false, default: {}
      t.decimal :percentage, precision: 5, scale: 4, null: false, default: 0
      t.string :device_name, limit: 100
      t.timestamps
    end
    add_index :reading_progresses, %i[ user_id book_id ], unique: true
    add_index :reading_progresses, %i[ user_id updated_at ]
  end
end
