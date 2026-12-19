class AddUpdatedAtIdIndexToBooks < ActiveRecord::Migration[8.1]
  def change
    add_index :books, %i[ updated_at id ]
  end
end
