class AddEstimatedReadingMinutesToBooks < ActiveRecord::Migration[8.1]
  def change
    add_column :books, :estimated_reading_minutes, :integer
    add_index :books, :estimated_reading_minutes
  end
end
