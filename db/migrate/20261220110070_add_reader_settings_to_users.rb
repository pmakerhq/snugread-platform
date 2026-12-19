class AddReaderSettingsToUsers < ActiveRecord::Migration[8.1]
  def change
    # SQLite adds a column with a static default without rewriting the table.
    safety_assured { add_column :users, :reader_settings, :json, null: false, default: {} }
  end
end
