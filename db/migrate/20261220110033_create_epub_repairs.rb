class CreateEpubRepairs < ActiveRecord::Migration[8.1]
  def change
    create_table :epub_repairs do |t|
      t.references :book, null: false, foreign_key: true, index: false
      t.references :user, null: true, foreign_key: true
      t.string :status, null: false, default: "pending"
      t.json :issues_before, null: false, default: []
      t.json :fixes, null: false, default: []
      t.json :remaining, null: false, default: []
      t.text :error_message
      t.references :file_backup, null: true, foreign_key: true
      t.timestamps
    end
    add_index :epub_repairs, %i[book_id created_at]
    add_index :epub_repairs, :status
  end
end
