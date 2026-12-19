class CreateAuthors < ActiveRecord::Migration[8.1]
  def change
    create_table :authors do |t|
      t.string :name, null: false
      t.string :sort_name, null: false
      t.string :normalized_name, null: false
      t.timestamps
    end
    add_index :authors, :normalized_name, unique: true
  end
end
