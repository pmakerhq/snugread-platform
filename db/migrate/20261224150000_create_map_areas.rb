# The neighbourhoods of the library map (LibraryMap).
class CreateMapAreas < ActiveRecord::Migration[8.1]
  def change
    create_table :map_areas do |t|
      t.json :subjects, null: false, default: []
      t.binary :centre, null: false
      t.float :x, null: false
      t.float :y, null: false
      t.integer :drawn_books, null: false, default: 0
      t.timestamps
    end
  end
end
