class CreateAssistantRequests < ActiveRecord::Migration[8.1]
  def change
    create_table :assistant_requests do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :book, null: false, foreign_key: { on_delete: :cascade }
      t.string :name, null: false, default: ""
      t.string :status, null: false
      t.integer :attempts, null: false, default: 0
      t.datetime :retry_at
      t.text :answer
      t.integer :read_characters
      t.string :read_digest, limit: 64
      t.timestamps

      t.index %i[ user_id book_id name ], unique: true
    end
  end
end
