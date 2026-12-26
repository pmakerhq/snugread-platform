# When a demo account is deleted (Demo). NULL for every other account: they stay.
class AddExpiresAtToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :expires_at, :datetime
  end
end
