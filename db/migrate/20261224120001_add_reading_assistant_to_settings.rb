class AddReadingAssistantToSettings < ActiveRecord::Migration[8.1]
  def change
    safety_assured { add_column :settings, :reading_assistant, :boolean, default: false, null: false }
    safety_assured { add_column :settings, :reading_assistant_cloud, :boolean, default: false, null: false }
  end
end
