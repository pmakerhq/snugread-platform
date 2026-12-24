class CreateAudiobooks < ActiveRecord::Migration[8.1]
  def change
    create_table :audiobooks do |t|
      t.references :library, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :book, foreign_key: { on_delete: :nullify }, index: { unique: true }
      t.string :relative_path, null: false
      t.string :fingerprint, limit: 64, null: false
      t.string :status, null: false, default: "pending"
      t.string :error_code
      t.string :title
      t.string :author
      t.float :duration
      t.json :tracks, null: false, default: []
      t.json :chapters, null: false, default: []
      t.json :places, null: false, default: []
      t.timestamps

      t.index %i[ library_id relative_path ], unique: true
    end
  end
end
