# The trace of the books deleted for good, for clients that sync incrementally.
class CreateBookDeletions < ActiveRecord::Migration[8.1]
  def change
    create_table :book_deletions do |t|
      t.bigint :book_id, null: false, index: { unique: true }
      t.bigint :library_id, null: false
      t.datetime :deleted_at, null: false, index: true
    end
  end
end
