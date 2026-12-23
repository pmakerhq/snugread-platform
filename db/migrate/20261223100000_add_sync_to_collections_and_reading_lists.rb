# Incremental sync of collections and reading lists, like bookmarks and highlights.
class AddSyncToCollectionsAndReadingLists < ActiveRecord::Migration[8.1]
  TABLES = %i[ collections reading_lists ].freeze

  def up
    TABLES.each do |table|
      add_column table, :uuid, :string, limit: 36
      add_index table, [ :user_id, :uuid ], unique: true
      add_index table, [ :user_id, :updated_at ]
    end
  end

  # Not remove_column: on SQLite it rebuilds the table, and dropping the old one inside the migration's
  # transaction cascades to collection_books and reading_list_items, emptying every collection and list.
  def down
    TABLES.each do |table|
      remove_index table, [ :user_id, :updated_at ]
      remove_index table, [ :user_id, :uuid ]
      safety_assured { execute "ALTER TABLE #{table} DROP COLUMN uuid" }
    end
  end
end
