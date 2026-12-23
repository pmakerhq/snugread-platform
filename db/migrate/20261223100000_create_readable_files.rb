class CreateReadableFiles < ActiveRecord::Migration[8.1]
  def change
    create_table :readable_files do |t|
      t.references :book, null: false, foreign_key: { on_delete: :cascade }, index: { unique: true }
      t.string :source_checksum, null: false, limit: 64
      t.string :status, null: false, default: "not_converted"
      t.string :checksum, limit: 64
      t.bigint :file_size
      t.string :error_code
      t.string :error_message

      t.timestamps
    end
  end
end
