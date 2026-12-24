class CreateAudiobookAlignments < ActiveRecord::Migration[8.1]
  def change
    create_table :audiobook_alignments do |t|
      t.references :audiobook, null: false, foreign_key: { on_delete: :cascade }, index: { unique: true }
      t.references :book, null: false, foreign_key: { on_delete: :cascade }
      t.string :status, null: false
      t.string :error_code
      t.float :listened, null: false, default: 0
      t.float :seconds_spent, null: false, default: 0
      t.integer :attempts, null: false, default: 0
      t.datetime :retry_at
      t.json :sentences, null: false, default: []
      t.timestamps
    end
  end
end
