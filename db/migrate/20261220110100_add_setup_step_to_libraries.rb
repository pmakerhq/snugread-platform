class AddSetupStepToLibraries < ActiveRecord::Migration[8.1]
  def change
    add_column :libraries, :setup_step, :string
  end
end
