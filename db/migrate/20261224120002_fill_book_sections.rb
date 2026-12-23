# Books indexed before book_sections existed are read once more in the background, after everything else
# (runs once on boot via db:prepare; the job is idempotent). Search keeps answering from the current index.
class FillBookSections < ActiveRecord::Migration[8.1]
  def up
    SearchIndexJob.fill_sections
  end

  def down
  end
end
