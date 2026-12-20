# Instance-wide switches an admin changes from the settings page. One row (Setting.instance).
class CreateSettings < ActiveRecord::Migration[8.1]
  def change
    create_table :settings do |t|
      t.boolean :ai_identification, null: false, default: false
      t.boolean :write_corrections, null: false, default: false
      t.timestamps
    end
  end
end
