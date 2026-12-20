# The AI identification answer waiting in the review queue, and when the book was last found verified
# (confirmed metadata, written into its file, file at its layout path).
class AddReviewStateToBooks < ActiveRecord::Migration[8.1]
  def change
    add_column :books, :ai_suggestion, :json
    add_column :books, :verified_at, :datetime
  end
end
