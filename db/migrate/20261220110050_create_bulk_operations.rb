class CreateBulkOperations < ActiveRecord::Migration[8.1]
  def change
    create_table :bulk_operations do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :action, null: false
      t.json :params, null: false, default: {}
      t.json :book_ids, null: false, default: []
      t.string :status, null: false, default: "pending"
      t.integer :succeeded_count, null: false, default: 0
      t.integer :failed_count, null: false, default: 0
      t.json :failures, null: false, default: []
      t.datetime :finished_at

      t.timestamps
    end
    add_index :bulk_operations, %i[ user_id created_at ]
    add_index :bulk_operations, :created_at
  end
end
