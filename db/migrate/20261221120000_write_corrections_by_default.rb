# Corrections are written into files by default on new installs; an existing choice is kept.
class WriteCorrectionsByDefault < ActiveRecord::Migration[8.1]
  def change
    change_column_default :settings, :write_corrections, from: false, to: true
  end
end
