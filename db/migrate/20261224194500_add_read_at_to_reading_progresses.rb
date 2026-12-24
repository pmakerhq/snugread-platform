# When the position was read, which is not when it reached the server: a device can be offline for days. Rows written
# before this column keep nil and fall back to updated_at (ReadingProgress#read_at).
class AddReadAtToReadingProgresses < ActiveRecord::Migration[8.1]
  def change
    add_column :reading_progresses, :read_at, :datetime
  end
end
