class AddActivityToBooks < ActiveRecord::Migration[8.1]
  def change
    add_column :books, :activity, :string
  end
end
