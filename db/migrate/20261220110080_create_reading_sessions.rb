class CreateReadingSessions < ActiveRecord::Migration[8.1]
  def change
    create_table :reading_sessions do |t|
      t.references :user, null: false, foreign_key: true
      t.references :book, null: false, foreign_key: { on_delete: :cascade }
      t.datetime :started_at, null: false
      t.datetime :ended_at, null: false
      t.decimal :progress_delta, precision: 5, scale: 4, null: false, default: 0
      t.integer :pages_read, null: false, default: 0
      t.string :device_name
      t.boolean :finished, null: false, default: false # the write that took the book past ReadStatus::FINISHED_AT

      t.timestamps
    end

    add_index :reading_sessions, [ :user_id, :started_at ]
    add_index :reading_sessions, [ :user_id, :book_id, :ended_at ]
  end
end
