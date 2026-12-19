# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_20_110000) do
  create_table "api_tokens", force: :cascade do |t|
    t.integer "user_id", null: false
    t.string "name", null: false
    t.string "token_digest", null: false
    t.datetime "last_used_at"
    t.datetime "revoked_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["token_digest"], name: "index_api_tokens_on_token_digest", unique: true
    t.index ["user_id"], name: "index_api_tokens_on_user_id"
  end

  create_table "books", force: :cascade do |t|
    t.integer "library_id", null: false
    t.string "relative_path", null: false
    t.string "format", null: false
    t.bigint "file_size", null: false
    t.datetime "file_mtime", null: false
    t.string "checksum", limit: 64, null: false
    t.string "status", default: "pending", null: false
    t.text "error_message"
    t.datetime "removed_at"
    t.string "title"
    t.string "sort_title"
    t.string "language"
    t.string "publisher"
    t.date "published_on"
    t.string "isbn"
    t.text "description"
    t.integer "page_count"
    t.integer "word_count"
    t.decimal "series_position", precision: 8, scale: 2
    t.json "locked_fields", default: [], null: false
    t.json "metadata_sources", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["checksum"], name: "index_books_on_checksum"
    t.index ["isbn"], name: "index_books_on_isbn"
    t.index ["library_id", "relative_path"], name: "index_books_on_library_id_and_relative_path", unique: true
    t.index ["library_id"], name: "index_books_on_library_id"
    t.index ["status"], name: "index_books_on_status"
  end

  create_table "file_backups", force: :cascade do |t|
    t.string "original_path", null: false
    t.string "backup_path", null: false
    t.string "checksum", limit: 64, null: false
    t.bigint "file_size", null: false
    t.string "reason", null: false
    t.json "details", default: {}, null: false
    t.integer "book_id"
    t.datetime "restored_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["book_id"], name: "index_file_backups_on_book_id"
    t.index ["created_at"], name: "index_file_backups_on_created_at"
  end

  create_table "libraries", force: :cascade do |t|
    t.string "name", null: false
    t.string "slug", null: false
    t.string "kind", null: false
    t.string "path", null: false
    t.boolean "writable", default: false, null: false
    t.datetime "last_scanned_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["path"], name: "index_libraries_on_path", unique: true
    t.index ["slug"], name: "index_libraries_on_slug", unique: true
  end

  create_table "sessions", force: :cascade do |t|
    t.integer "user_id", null: false
    t.string "ip_address"
    t.string "user_agent"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_sessions_on_user_id"
  end

  create_table "users", force: :cascade do |t|
    t.string "email_address", null: false
    t.string "password_digest", null: false
    t.string "role", default: "member", null: false
    t.datetime "disabled_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "locale"
    t.datetime "magic_link_consumed_at"
    t.index ["email_address"], name: "index_users_on_email_address", unique: true
  end

  add_foreign_key "api_tokens", "users"
  add_foreign_key "books", "libraries"
  add_foreign_key "sessions", "users"
end
