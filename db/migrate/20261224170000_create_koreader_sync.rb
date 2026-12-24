# KOReader sync (docs/decisions/0005-koreader-sync.md): the password of the devices, the last position they
# sent per document, and the digests a document is recognized by.
class CreateKoreaderSync < ActiveRecord::Migration[8.1]
  def change
    create_table :koreader_credentials do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: { unique: true }
      t.string :key_digest, null: false, limit: 64
      t.datetime :last_used_at

      t.timestamps
    end

    create_table :koreader_positions do |t|
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :document, null: false, limit: 64
      t.string :progress, null: false
      t.float :percentage, null: false
      t.string :device, null: false
      t.string :device_id

      t.timestamps

      t.index %i[ user_id document ], unique: true
      t.index %i[ user_id updated_at ]
    end

    create_table :book_digests do |t|
      t.references :book, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :kind, null: false
      t.string :digest, null: false, limit: 32

      t.timestamps

      t.index %i[ book_id kind digest ], unique: true
      t.index :digest
    end
  end
end
