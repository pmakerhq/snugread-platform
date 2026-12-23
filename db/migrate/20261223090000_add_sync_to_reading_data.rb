# Incremental sync of books, bookmarks, highlights and read statuses: a trace of what was deleted, a client-generated
# identifier that makes a create safe to retry, and the index each sync list reads.
class AddSyncToReadingData < ActiveRecord::Migration[8.1]
  def change
    create_table :deletions do |t|
      # The owner of the record: a user, or the library of a book. That library may be gone too, so it has no foreign key.
      t.references :user, index: false, foreign_key: { on_delete: :cascade }
      t.bigint :library_id
      t.string :record_type, null: false
      t.bigint :record_id, null: false
      t.datetime :deleted_at, null: false
      t.index [ :user_id, :record_type, :record_id ], unique: true
      t.index [ :record_type, :deleted_at ]
    end

    %i[ annotations bookmarks ].each do |table|
      add_column table, :uuid, :string, limit: 36
      add_index table, [ :user_id, :uuid ], unique: true
    end

    %i[ annotations bookmarks read_statuses ].each { |table| add_index table, [ :user_id, :updated_at ] }
  end
end
