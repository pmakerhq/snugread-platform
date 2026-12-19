class CreateFileBackups < ActiveRecord::Migration[8.1]
  def change
    create_table :file_backups do |t|
      t.string :original_path, null: false
      t.string :backup_path, null: false
      t.string :checksum, limit: 64, null: false
      t.bigint :file_size, null: false
      t.string :reason, null: false
      t.json :details, null: false, default: {}
      # No foreign key yet: books does not exist in wave 1. The first issue with Book adds it
      # (on_delete: :nullify so backups outlive a removed book).
      t.integer :book_id
      t.datetime :restored_at

      t.timestamps
    end

    add_index :file_backups, :book_id
    add_index :file_backups, :created_at
  end
end
