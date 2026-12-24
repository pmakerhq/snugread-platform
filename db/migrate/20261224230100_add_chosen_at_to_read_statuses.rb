# When the user chose the status, for one chosen offline and sent later. Rows from before keep NULL: they only know when
# they were written (ReadStatus#chosen_at).
class AddChosenAtToReadStatuses < ActiveRecord::Migration[8.1]
  def change
    add_column :read_statuses, :chosen_at, :datetime
  end
end
