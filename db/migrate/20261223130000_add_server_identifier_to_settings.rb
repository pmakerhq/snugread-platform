# The public identifier of the server (Setting.instance.server_identifier): random, given once to an existing install.
class AddServerIdentifierToSettings < ActiveRecord::Migration[8.1]
  def up
    add_column :settings, :server_identifier, :string, limit: 36
    # One row at most, written once.
    safety_assured { execute "UPDATE settings SET server_identifier = #{quote(SecureRandom.uuid)}" }
    change_column_null :settings, :server_identifier, false
  end

  def down
    remove_column :settings, :server_identifier
  end
end
