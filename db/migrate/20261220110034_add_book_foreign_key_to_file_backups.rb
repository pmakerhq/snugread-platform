class AddBookForeignKeyToFileBackups < ActiveRecord::Migration[8.1]
  def change
    add_foreign_key :file_backups, :books, on_delete: :nullify
  end
end
