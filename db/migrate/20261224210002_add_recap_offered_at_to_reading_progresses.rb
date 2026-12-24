class AddRecapOfferedAtToReadingProgresses < ActiveRecord::Migration[8.1]
  def change
    add_column :reading_progresses, :recap_offered_at, :datetime
  end
end
