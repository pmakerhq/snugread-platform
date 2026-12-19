class MoveOnboardingReadingPreferencesToReaderSettings < ActiveRecord::Migration[8.1]
  def up
    # Onboarding choices become reader settings, the only preferences the reader reads. Onboarding's
    # "sans" is the reader's "sans_serif"; the other values are identical.
    safety_assured do
      execute <<~SQL
        UPDATE users SET reader_settings = json_set(reader_settings, '$.theme', reading_theme) WHERE reading_theme IS NOT NULL
      SQL
      execute <<~SQL
        UPDATE users SET reader_settings = json_set(reader_settings, '$.font', CASE reading_font WHEN 'sans' THEN 'sans_serif' ELSE reading_font END) WHERE reading_font IS NOT NULL
      SQL
      remove_column :users, :reading_theme
      remove_column :users, :reading_font
    end
  end

  def down
    add_column :users, :reading_theme, :string
    add_column :users, :reading_font, :string
    safety_assured do
      execute <<~SQL
        UPDATE users SET reading_theme = json_extract(reader_settings, '$.theme') WHERE json_extract(reader_settings, '$.theme') IN ('light', 'dark', 'sepia')
      SQL
      execute <<~SQL
        UPDATE users SET reading_font = CASE json_extract(reader_settings, '$.font') WHEN 'sans_serif' THEN 'sans' ELSE json_extract(reader_settings, '$.font') END WHERE json_extract(reader_settings, '$.font') IN ('serif', 'sans_serif', 'dyslexic')
      SQL
    end
  end
end
