class AddMagicLinkConsumedAtToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :magic_link_consumed_at, :datetime
  end
end
