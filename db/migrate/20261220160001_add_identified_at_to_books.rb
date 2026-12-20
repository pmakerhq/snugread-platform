# When AI identification last ran for a book: it runs once per book unless asked again.
class AddIdentifiedAtToBooks < ActiveRecord::Migration[8.1]
  def change
    add_column :books, :identified_at, :datetime
  end
end
