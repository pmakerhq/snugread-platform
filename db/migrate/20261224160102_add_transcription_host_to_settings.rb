class AddTranscriptionHostToSettings < ActiveRecord::Migration[8.1]
  def change
    add_column :settings, :transcription_host, :string
  end
end
