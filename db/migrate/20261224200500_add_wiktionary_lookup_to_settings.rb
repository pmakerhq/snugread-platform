class AddWiktionaryLookupToSettings < ActiveRecord::Migration[8.1]
  def change
    safety_assured { add_column :settings, :wiktionary_lookup, :boolean, default: false, null: false }
  end
end
