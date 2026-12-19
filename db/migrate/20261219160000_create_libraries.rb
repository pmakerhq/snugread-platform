class CreateLibraries < ActiveRecord::Migration[8.1]
  def change
    create_table :libraries do |t|
      t.string :name, null: false
      t.string :slug, null: false
      t.string :kind, null: false
      t.string :path, null: false
      t.boolean :writable, null: false, default: false
      t.datetime :last_scanned_at

      t.timestamps
    end

    add_index :libraries, :slug, unique: true
    add_index :libraries, :path, unique: true
  end
end
