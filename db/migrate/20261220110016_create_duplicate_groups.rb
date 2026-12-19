class CreateDuplicateGroups < ActiveRecord::Migration[8.1]
  def change
    create_table :duplicate_groups do |t|
      t.integer :kind, null: false
      t.string :match_key, null: false
      t.integer :resolution, null: false, default: 0
      t.references :kept_book, null: true, foreign_key: { to_table: :books, on_delete: :nullify }
      t.references :resolved_by, null: true, foreign_key: { to_table: :users, on_delete: :nullify }
      t.datetime :resolved_at
      t.timestamps
    end
    add_index :duplicate_groups, %i[ kind match_key ], unique: true
    add_index :duplicate_groups, :resolution
  end
end
