# One row per highlight, rowid = annotations.id. Kept in step by Annotation; existing highlights are indexed here,
# in one statement: tens of thousands take about a second.
class CreateAnnotationSearchEntries < ActiveRecord::Migration[8.1]
  def up
    create_virtual_table :annotation_search_entries, :fts5, [ "text", "note", "tokenize='unicode61 remove_diacritics 2'" ]
    safety_assured { execute "INSERT INTO annotation_search_entries (rowid, text, note) SELECT id, text, COALESCE(note, '') FROM annotations" }
  end

  def down
    drop_table :annotation_search_entries
  end
end
