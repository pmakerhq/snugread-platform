# The web reader kept the first 1,000 characters of a highlight in its locator, and up to 5,000 in `text`. Readers without
# CFI draw the locator's words (docs/decisions/0004-text-anchor.md): give them the whole text, and a new updated_at so
# that clients fetch it.
class CompleteHighlightQuotes < ActiveRecord::Migration[8.1]
  def up
    safety_assured do
      execute <<~SQL
        UPDATE annotations SET locator = json_set(locator, '$.text.highlight', text), updated_at = #{quote(connection.quoted_date(Time.current))}
        WHERE json_extract(locator, '$.locations.cfi') IS NOT NULL
          AND length(text) > length(json_extract(locator, '$.text.highlight'))
      SQL
    end
  end

  def down
  end
end
