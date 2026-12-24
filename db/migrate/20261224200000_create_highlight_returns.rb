# Highlights that come back (docs/v2.md, section 10): when each one was last shown, and what the reader answered.
class CreateHighlightReturns < ActiveRecord::Migration[8.1]
  def change
    create_table :highlight_returns do |t|
      t.references :annotation, null: false, foreign_key: { on_delete: :cascade }, index: { unique: true }
      t.date :shown_on, null: false
      t.date :due_on
      t.integer :interval_days, null: false, default: 0
      t.datetime :dismissed_at

      t.timestamps

      t.index :shown_on
    end

    # The day the current three were picked, in the reader's time zone.
    add_column :users, :highlights_returned_on, :date
  end
end
