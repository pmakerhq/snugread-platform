class AddEnrichedAtToBooks < ActiveRecord::Migration[8.1]
  def change
    add_column :books, :enriched_at, :datetime
  end
end
