class CreateBooks < ActiveRecord::Migration[8.1]
  def change
    create_table :books do |t|
      t.references :library, null: false, foreign_key: true
      t.string :relative_path, null: false
      t.string :format, null: false
      t.bigint :file_size, null: false
      t.datetime :file_mtime, precision: 6, null: false
      t.string :checksum, limit: 64, null: false
      t.string :status, null: false, default: "pending"
      t.text :error_message
      t.datetime :removed_at

      t.string :title
      t.string :sort_title
      t.string :language
      t.string :publisher
      t.date :published_on
      t.string :isbn
      t.text :description
      t.integer :page_count
      t.integer :word_count
      t.decimal :series_position, precision: 8, scale: 2
      t.json :locked_fields, null: false, default: []
      t.json :metadata_sources, null: false, default: {}

      t.timestamps
    end

    add_index :books, %i[library_id relative_path], unique: true
    add_index :books, :checksum
    add_index :books, :status
    add_index :books, :isbn
  end
end
