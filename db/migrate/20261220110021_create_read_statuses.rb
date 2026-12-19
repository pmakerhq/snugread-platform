class CreateReadStatuses < ActiveRecord::Migration[8.1]
  def change
    create_table :read_statuses do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.references :book, null: false, foreign_key: { on_delete: :cascade }
      t.integer :status, null: false
      t.datetime :finished_at
      t.integer :source, null: false, default: 0

      t.timestamps
    end
    add_index :read_statuses, %i[ user_id book_id ], unique: true
    add_index :read_statuses, %i[ user_id status updated_at ]
  end
end
