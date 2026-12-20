# Per-book metadata history: what changed, from what to what, which source wrote it, and the file
# backup taken before the change was written into the file.
class CreateBookChanges < ActiveRecord::Migration[8.1]
  def change
    create_table :book_changes do |t|
      t.references :book, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.references :file_backup, foreign_key: { on_delete: :nullify }
      t.string :field, null: false
      t.text :old_value
      t.text :new_value
      t.string :source, null: false
      t.datetime :created_at, null: false
    end
    add_index :book_changes, [ :book_id, :created_at ]
  end
end
