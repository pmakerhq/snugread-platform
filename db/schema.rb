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

ActiveRecord::Schema[8.1].define(version: 2026_12_27_090000) do
  create_table "active_storage_attachments", force: :cascade do |t|
    t.string "name", null: false
    t.string "record_type", null: false
    t.bigint "record_id", null: false
    t.bigint "blob_id", null: false
    t.datetime "created_at", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.string "key", null: false
    t.string "filename", null: false
    t.string "content_type"
    t.text "metadata"
    t.string "service_name", null: false
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.datetime "created_at", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "annotations", force: :cascade do |t|
    t.integer "user_id", null: false
    t.integer "book_id", null: false
    t.json "locator", null: false
    t.text "text", null: false
    t.string "color", default: "yellow", null: false
    t.text "note"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "uuid", limit: 36
    t.string "share_token", limit: 22
    t.index ["book_id"], name: "index_annotations_on_book_id"
    t.index ["share_token"], name: "index_annotations_on_share_token", unique: true
    t.index ["user_id", "book_id"], name: "index_annotations_on_user_id_and_book_id"
    t.index ["user_id", "updated_at"], name: "index_annotations_on_user_id_and_updated_at"
    t.index ["user_id", "uuid"], name: "index_annotations_on_user_id_and_uuid", unique: true
  end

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

  create_table "assistant_requests", force: :cascade do |t|
    t.integer "user_id", null: false
    t.integer "book_id", null: false
    t.string "name", default: "", null: false
    t.string "status", null: false
    t.integer "attempts", default: 0, null: false
    t.datetime "retry_at"
    t.text "answer"
    t.integer "read_characters"
    t.string "read_digest", limit: 64
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["book_id"], name: "index_assistant_requests_on_book_id"
    t.index ["user_id", "book_id", "name"], name: "index_assistant_requests_on_user_id_and_book_id_and_name", unique: true
  end

  create_table "audiobook_alignments", force: :cascade do |t|
    t.integer "audiobook_id", null: false
    t.integer "book_id", null: false
    t.string "status", null: false
    t.string "error_code"
    t.float "listened", default: 0.0, null: false
    t.float "seconds_spent", default: 0.0, null: false
    t.integer "attempts", default: 0, null: false
    t.datetime "retry_at"
    t.json "sentences", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["audiobook_id"], name: "index_audiobook_alignments_on_audiobook_id", unique: true
    t.index ["book_id"], name: "index_audiobook_alignments_on_book_id"
  end

  create_table "audiobooks", force: :cascade do |t|
    t.integer "library_id", null: false
    t.integer "book_id"
    t.string "relative_path", null: false
    t.string "fingerprint", limit: 64, null: false
    t.string "status", default: "pending", null: false
    t.string "error_code"
    t.string "title"
    t.string "author"
    t.float "duration"
    t.json "tracks", default: [], null: false
    t.json "chapters", default: [], null: false
    t.json "places", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["book_id"], name: "index_audiobooks_on_book_id", unique: true
    t.index ["library_id", "relative_path"], name: "index_audiobooks_on_library_id_and_relative_path", unique: true
  end

  create_table "authors", force: :cascade do |t|
    t.string "name", null: false
    t.string "sort_name", null: false
    t.string "normalized_name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["normalized_name"], name: "index_authors_on_normalized_name", unique: true
    t.index ["sort_name"], name: "index_authors_on_sort_name"
  end

  create_table "book_authors", force: :cascade do |t|
    t.integer "book_id", null: false
    t.integer "author_id", null: false
    t.string "role", default: "author", null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["author_id", "book_id"], name: "index_book_authors_on_author_id_and_book_id"
    t.index ["author_id"], name: "index_book_authors_on_author_id"
    t.index ["book_id", "author_id", "role"], name: "index_book_authors_on_book_id_and_author_id_and_role", unique: true
    t.index ["book_id"], name: "index_book_authors_on_book_id"
  end

  create_table "book_changes", force: :cascade do |t|
    t.integer "book_id", null: false
    t.integer "file_backup_id"
    t.string "field", null: false
    t.text "old_value"
    t.text "new_value"
    t.string "source", null: false
    t.datetime "created_at", null: false
    t.index ["book_id", "created_at"], name: "index_book_changes_on_book_id_and_created_at"
    t.index ["file_backup_id"], name: "index_book_changes_on_file_backup_id"
  end

  create_table "book_digests", force: :cascade do |t|
    t.integer "book_id", null: false
    t.string "kind", null: false
    t.string "digest", limit: 32, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["book_id", "kind", "digest"], name: "index_book_digests_on_book_id_and_kind_and_digest", unique: true
    t.index ["digest"], name: "index_book_digests_on_digest"
  end

  create_table "book_meanings", force: :cascade do |t|
    t.integer "book_id", null: false
    t.string "embed_model", null: false
    t.integer "sections_read", default: 0, null: false
    t.integer "map_area_id"
    t.float "map_distance"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["book_id"], name: "index_book_meanings_on_book_id", unique: true
    t.index ["map_area_id"], name: "index_book_meanings_on_map_area_id"
  end

  create_table "book_sections", force: :cascade do |t|
    t.integer "book_id", null: false
    t.integer "position", null: false
    t.string "href", null: false
    t.string "title"
    t.float "start_fraction", null: false
    t.float "end_fraction", null: false
    t.integer "text_offset", null: false
    t.integer "characters", null: false
    t.index ["book_id", "position"], name: "index_book_sections_on_book_id_and_position", unique: true
  end

  create_table "book_tags", force: :cascade do |t|
    t.integer "book_id", null: false
    t.integer "tag_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["book_id", "tag_id"], name: "index_book_tags_on_book_id_and_tag_id", unique: true
    t.index ["book_id"], name: "index_book_tags_on_book_id"
    t.index ["tag_id"], name: "index_book_tags_on_tag_id"
  end

  create_table "bookmarks", force: :cascade do |t|
    t.integer "user_id", null: false
    t.integer "book_id", null: false
    t.json "locator", null: false
    t.string "label", limit: 200
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "uuid", limit: 36
    t.index ["book_id"], name: "index_bookmarks_on_book_id"
    t.index ["user_id", "book_id", "created_at"], name: "index_bookmarks_on_user_id_and_book_id_and_created_at"
    t.index ["user_id", "updated_at"], name: "index_bookmarks_on_user_id_and_updated_at"
    t.index ["user_id", "uuid"], name: "index_bookmarks_on_user_id_and_uuid", unique: true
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
    t.integer "series_id"
    t.datetime "analyzed_at"
    t.datetime "search_indexed_at"
    t.integer "estimated_reading_minutes"
    t.datetime "enriched_at"
    t.string "duplicate_key"
    t.string "activity"
    t.boolean "image_only", default: false, null: false
    t.datetime "identified_at"
    t.json "ai_suggestion"
    t.datetime "verified_at"
    t.index "library_id, removed_at, lower(sort_title), id", name: "index_books_on_library_and_title_order"
    t.index "removed_at, lower(sort_title), id", name: "index_books_on_title_order"
    t.index ["checksum"], name: "index_books_on_checksum"
    t.index ["duplicate_key"], name: "index_books_on_duplicate_key"
    t.index ["estimated_reading_minutes"], name: "index_books_on_estimated_reading_minutes"
    t.index ["isbn"], name: "index_books_on_isbn"
    t.index ["library_id", "created_at"], name: "index_books_on_library_id_and_created_at"
    t.index ["library_id", "relative_path"], name: "index_books_on_library_id_and_relative_path", unique: true
    t.index ["library_id"], name: "index_books_on_library_id"
    t.index ["series_id", "series_position"], name: "index_books_on_series_id_and_series_position"
    t.index ["series_id"], name: "index_books_on_series_id"
    t.index ["status", "library_id"], name: "index_books_on_status_and_library_id"
    t.index ["status"], name: "index_books_on_status"
    t.index ["updated_at", "id"], name: "index_books_on_updated_at_and_id"
  end

  create_table "bulk_operations", force: :cascade do |t|
    t.integer "user_id", null: false
    t.string "action", null: false
    t.json "params", default: {}, null: false
    t.json "book_ids", default: [], null: false
    t.string "status", default: "pending", null: false
    t.integer "succeeded_count", default: 0, null: false
    t.integer "failed_count", default: 0, null: false
    t.json "failures", default: [], null: false
    t.datetime "finished_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_at"], name: "index_bulk_operations_on_created_at"
    t.index ["user_id", "created_at"], name: "index_bulk_operations_on_user_id_and_created_at"
  end

  create_table "collection_books", force: :cascade do |t|
    t.integer "collection_id", null: false
    t.integer "book_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["book_id"], name: "index_collection_books_on_book_id"
    t.index ["collection_id", "book_id"], name: "index_collection_books_on_collection_id_and_book_id", unique: true
    t.index ["collection_id"], name: "index_collection_books_on_collection_id"
  end

  create_table "collections", force: :cascade do |t|
    t.integer "user_id", null: false
    t.string "name", limit: 100, null: false
    t.text "description"
    t.integer "collection_books_count", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "uuid", limit: 36
    t.index ["user_id", "name"], name: "index_collections_on_user_id_and_name", unique: true
    t.index ["user_id", "updated_at"], name: "index_collections_on_user_id_and_updated_at"
    t.index ["user_id", "uuid"], name: "index_collections_on_user_id_and_uuid", unique: true
    t.index ["user_id"], name: "index_collections_on_user_id"
  end

  create_table "comic_pages", force: :cascade do |t|
    t.integer "book_id", null: false
    t.integer "position", null: false
    t.string "entry_name", null: false
    t.string "sha256", limit: 64, null: false
    t.string "dhash", limit: 16, null: false
    t.boolean "uniform", default: false, null: false
    t.boolean "repeated_in_book", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["book_id", "position"], name: "index_comic_pages_on_book_id_and_position", unique: true
    t.index ["dhash"], name: "index_comic_pages_on_dhash"
    t.index ["sha256"], name: "index_comic_pages_on_sha256"
  end

  create_table "comic_settings", force: :cascade do |t|
    t.integer "user_id", null: false
    t.integer "series_id"
    t.integer "book_id"
    t.string "direction"
    t.string "layout"
    t.json "standalone_pages", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["book_id"], name: "index_comic_settings_on_book_id"
    t.index ["series_id"], name: "index_comic_settings_on_series_id"
    t.index ["user_id", "book_id"], name: "index_comic_settings_on_user_id_and_book_id", unique: true
    t.index ["user_id", "series_id"], name: "index_comic_settings_on_user_id_and_series_id", unique: true
    t.check_constraint "(series_id IS NULL) <> (book_id IS NULL)", name: "comic_settings_series_or_book"
  end

  create_table "deletions", force: :cascade do |t|
    t.integer "user_id"
    t.bigint "library_id"
    t.string "record_type", null: false
    t.bigint "record_id", null: false
    t.datetime "deleted_at", null: false
    t.index ["record_type", "deleted_at"], name: "index_deletions_on_record_type_and_deleted_at"
    t.index ["user_id", "record_type", "record_id"], name: "index_deletions_on_user_id_and_record_type_and_record_id", unique: true
  end

  create_table "duplicate_groups", force: :cascade do |t|
    t.integer "kind", null: false
    t.string "match_key", null: false
    t.integer "resolution", default: 0, null: false
    t.integer "kept_book_id"
    t.integer "resolved_by_id"
    t.datetime "resolved_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["kept_book_id"], name: "index_duplicate_groups_on_kept_book_id"
    t.index ["kind", "match_key"], name: "index_duplicate_groups_on_kind_and_match_key", unique: true
    t.index ["resolution"], name: "index_duplicate_groups_on_resolution"
    t.index ["resolved_by_id"], name: "index_duplicate_groups_on_resolved_by_id"
  end

  create_table "epub_repairs", force: :cascade do |t|
    t.integer "book_id", null: false
    t.integer "user_id"
    t.string "status", default: "pending", null: false
    t.json "issues_before", default: [], null: false
    t.json "fixes", default: [], null: false
    t.json "remaining", default: [], null: false
    t.text "error_message"
    t.integer "file_backup_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["book_id", "created_at"], name: "index_epub_repairs_on_book_id_and_created_at"
    t.index ["file_backup_id"], name: "index_epub_repairs_on_file_backup_id"
    t.index ["status"], name: "index_epub_repairs_on_status"
    t.index ["user_id"], name: "index_epub_repairs_on_user_id"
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

  create_table "highlight_returns", force: :cascade do |t|
    t.integer "annotation_id", null: false
    t.date "shown_on", null: false
    t.date "due_on"
    t.integer "interval_days", default: 0, null: false
    t.datetime "dismissed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["annotation_id"], name: "index_highlight_returns_on_annotation_id", unique: true
    t.index ["shown_on"], name: "index_highlight_returns_on_shown_on"
  end

  create_table "koreader_credentials", force: :cascade do |t|
    t.integer "user_id", null: false
    t.string "key_digest", limit: 64, null: false
    t.datetime "last_used_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_koreader_credentials_on_user_id", unique: true
  end

  create_table "koreader_positions", force: :cascade do |t|
    t.integer "user_id", null: false
    t.string "document", limit: 64, null: false
    t.string "progress", null: false
    t.float "percentage", null: false
    t.string "device", null: false
    t.string "device_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id", "document"], name: "index_koreader_positions_on_user_id_and_document", unique: true
    t.index ["user_id", "updated_at"], name: "index_koreader_positions_on_user_id_and_updated_at"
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
    t.string "setup_step"
    t.index ["path"], name: "index_libraries_on_path", unique: true
    t.index ["slug"], name: "index_libraries_on_slug", unique: true
  end

  create_table "map_areas", force: :cascade do |t|
    t.json "subjects", default: [], null: false
    t.binary "centre", null: false
    t.integer "position", null: false
    t.integer "drawn_books", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "meaning_vectors", force: :cascade do |t|
    t.integer "book_meaning_id", null: false
    t.string "kind", null: false
    t.integer "section"
    t.integer "text_offset", default: 0, null: false
    t.integer "characters", default: 0, null: false
    t.binary "vector", null: false
    t.index ["book_meaning_id", "kind", "text_offset"], name: "idx_on_book_meaning_id_kind_text_offset_82dde662d5", unique: true
    t.index ["kind"], name: "index_meaning_vectors_on_kind"
  end

  create_table "read_statuses", force: :cascade do |t|
    t.integer "user_id", null: false
    t.integer "book_id", null: false
    t.integer "status", null: false
    t.datetime "finished_at"
    t.integer "source", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "chosen_at"
    t.index ["book_id"], name: "index_read_statuses_on_book_id"
    t.index ["user_id", "book_id"], name: "index_read_statuses_on_user_id_and_book_id", unique: true
    t.index ["user_id", "status", "updated_at"], name: "index_read_statuses_on_user_id_and_status_and_updated_at"
    t.index ["user_id", "updated_at"], name: "index_read_statuses_on_user_id_and_updated_at"
    t.index ["user_id"], name: "index_read_statuses_on_user_id"
  end

  create_table "readable_files", force: :cascade do |t|
    t.integer "book_id", null: false
    t.string "source_checksum", limit: 64, null: false
    t.string "status", default: "not_converted", null: false
    t.string "checksum", limit: 64
    t.bigint "file_size"
    t.string "error_code"
    t.string "error_message"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["book_id"], name: "index_readable_files_on_book_id", unique: true
  end

  create_table "reading_list_items", force: :cascade do |t|
    t.integer "reading_list_id", null: false
    t.integer "book_id", null: false
    t.integer "position", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["book_id"], name: "index_reading_list_items_on_book_id"
    t.index ["reading_list_id", "book_id"], name: "index_reading_list_items_on_reading_list_id_and_book_id", unique: true
    t.index ["reading_list_id", "position"], name: "index_reading_list_items_on_reading_list_id_and_position"
  end

  create_table "reading_lists", force: :cascade do |t|
    t.integer "user_id", null: false
    t.string "name", limit: 100, null: false
    t.text "description"
    t.integer "reading_list_items_count", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "uuid", limit: 36
    t.index ["user_id", "name"], name: "index_reading_lists_on_user_id_and_name", unique: true
    t.index ["user_id", "updated_at"], name: "index_reading_lists_on_user_id_and_updated_at"
    t.index ["user_id", "uuid"], name: "index_reading_lists_on_user_id_and_uuid", unique: true
    t.index ["user_id"], name: "index_reading_lists_on_user_id"
  end

  create_table "reading_progresses", force: :cascade do |t|
    t.integer "user_id", null: false
    t.integer "book_id", null: false
    t.json "locator", default: {}, null: false
    t.decimal "percentage", precision: 5, scale: 4, default: "0.0", null: false
    t.string "device_name", limit: 100
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "read_at"
    t.datetime "recap_offered_at"
    t.index ["book_id"], name: "index_reading_progresses_on_book_id"
    t.index ["user_id", "book_id"], name: "index_reading_progresses_on_user_id_and_book_id", unique: true
    t.index ["user_id", "updated_at"], name: "index_reading_progresses_on_user_id_and_updated_at"
    t.index ["user_id"], name: "index_reading_progresses_on_user_id"
  end

  create_table "reading_sessions", force: :cascade do |t|
    t.integer "user_id", null: false
    t.integer "book_id", null: false
    t.datetime "started_at", null: false
    t.datetime "ended_at", null: false
    t.decimal "progress_delta", precision: 5, scale: 4, default: "0.0", null: false
    t.integer "pages_read", default: 0, null: false
    t.string "device_name"
    t.boolean "finished", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["book_id"], name: "index_reading_sessions_on_book_id"
    t.index ["user_id", "book_id", "ended_at"], name: "index_reading_sessions_on_user_id_and_book_id_and_ended_at"
    t.index ["user_id", "started_at"], name: "index_reading_sessions_on_user_id_and_started_at"
    t.index ["user_id"], name: "index_reading_sessions_on_user_id"
  end

  create_table "recaps", force: :cascade do |t|
    t.integer "book_id", null: false
    t.integer "user_id"
    t.string "digest", limit: 64, null: false
    t.text "chapter"
    t.text "story"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["book_id", "digest"], name: "index_recaps_on_book_id_and_digest", unique: true
    t.index ["user_id"], name: "index_recaps_on_user_id"
  end

  create_table "saved_filters", force: :cascade do |t|
    t.integer "user_id", null: false
    t.string "name", limit: 100, null: false
    t.json "params", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id", "name"], name: "index_saved_filters_on_user_id_and_name", unique: true
    t.index ["user_id"], name: "index_saved_filters_on_user_id"
  end

  create_table "series", force: :cascade do |t|
    t.string "name", null: false
    t.string "sort_name", null: false
    t.string "normalized_name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["normalized_name"], name: "index_series_on_normalized_name", unique: true
    t.index ["sort_name"], name: "index_series_on_sort_name"
  end

  create_table "sessions", force: :cascade do |t|
    t.integer "user_id", null: false
    t.string "ip_address"
    t.string "user_agent"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_sessions_on_user_id"
  end

  create_table "settings", force: :cascade do |t|
    t.boolean "ai_identification", default: false, null: false
    t.boolean "write_corrections", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "server_identifier", limit: 36, null: false
    t.boolean "reading_assistant", default: false, null: false
    t.boolean "reading_assistant_cloud", default: false, null: false
    t.boolean "wiktionary_lookup", default: false, null: false
    t.string "transcription_host"
  end

  create_table "shared_goal_members", force: :cascade do |t|
    t.integer "shared_goal_id", null: false
    t.integer "user_id", null: false
    t.string "status", null: false
    t.boolean "reached", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["shared_goal_id", "user_id"], name: "index_shared_goal_members_on_shared_goal_id_and_user_id", unique: true
    t.index ["user_id"], name: "index_shared_goal_members_on_user_id"
  end

  create_table "shared_goals", force: :cascade do |t|
    t.integer "user_id", null: false
    t.integer "book_id", null: false
    t.decimal "percentage", precision: 5, scale: 4, null: false
    t.integer "page"
    t.string "title"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["book_id"], name: "index_shared_goals_on_book_id"
    t.index ["user_id", "book_id"], name: "index_shared_goals_on_user_id_and_book_id", unique: true
  end

  create_table "tags", force: :cascade do |t|
    t.string "name", null: false
    t.string "normalized_name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["normalized_name"], name: "index_tags_on_normalized_name", unique: true
  end

  create_table "tonight_refusals", force: :cascade do |t|
    t.integer "user_id", null: false
    t.integer "book_id", null: false
    t.datetime "expires_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["book_id"], name: "index_tonight_refusals_on_book_id"
    t.index ["user_id", "book_id"], name: "index_tonight_refusals_on_user_id_and_book_id", unique: true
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
    t.datetime "onboarded_at"
    t.json "reader_settings", default: {}, null: false
    t.date "highlights_returned_on"
    t.string "name", limit: 40
    t.datetime "expires_at"
    t.index ["email_address"], name: "index_users_on_email_address", unique: true
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "annotations", "books", on_delete: :cascade
  add_foreign_key "annotations", "users"
  add_foreign_key "api_tokens", "users"
  add_foreign_key "assistant_requests", "books", on_delete: :cascade
  add_foreign_key "assistant_requests", "users", on_delete: :cascade
  add_foreign_key "audiobook_alignments", "audiobooks", on_delete: :cascade
  add_foreign_key "audiobook_alignments", "books", on_delete: :cascade
  add_foreign_key "audiobooks", "books", on_delete: :nullify
  add_foreign_key "audiobooks", "libraries", on_delete: :cascade
  add_foreign_key "book_authors", "authors"
  add_foreign_key "book_authors", "books"
  add_foreign_key "book_changes", "books", on_delete: :cascade
  add_foreign_key "book_changes", "file_backups", on_delete: :nullify
  add_foreign_key "book_digests", "books", on_delete: :cascade
  add_foreign_key "book_meanings", "books", on_delete: :cascade
  add_foreign_key "book_meanings", "map_areas", on_delete: :nullify
  add_foreign_key "book_sections", "books", on_delete: :cascade
  add_foreign_key "book_tags", "books"
  add_foreign_key "book_tags", "tags"
  add_foreign_key "bookmarks", "books", on_delete: :cascade
  add_foreign_key "bookmarks", "users"
  add_foreign_key "books", "libraries"
  add_foreign_key "books", "series"
  add_foreign_key "bulk_operations", "users", on_delete: :cascade
  add_foreign_key "collection_books", "books", on_delete: :cascade
  add_foreign_key "collection_books", "collections", on_delete: :cascade
  add_foreign_key "collections", "users", on_delete: :cascade
  add_foreign_key "comic_pages", "books", on_delete: :cascade
  add_foreign_key "comic_settings", "books", on_delete: :cascade
  add_foreign_key "comic_settings", "series", on_delete: :cascade
  add_foreign_key "comic_settings", "users", on_delete: :cascade
  add_foreign_key "deletions", "users", on_delete: :cascade
  add_foreign_key "duplicate_groups", "books", column: "kept_book_id", on_delete: :nullify
  add_foreign_key "duplicate_groups", "users", column: "resolved_by_id", on_delete: :nullify
  add_foreign_key "epub_repairs", "books"
  add_foreign_key "epub_repairs", "file_backups"
  add_foreign_key "epub_repairs", "users"
  add_foreign_key "file_backups", "books", on_delete: :nullify
  add_foreign_key "highlight_returns", "annotations", on_delete: :cascade
  add_foreign_key "koreader_credentials", "users", on_delete: :cascade
  add_foreign_key "koreader_positions", "users", on_delete: :cascade
  add_foreign_key "meaning_vectors", "book_meanings", on_delete: :cascade
  add_foreign_key "read_statuses", "books", on_delete: :cascade
  add_foreign_key "read_statuses", "users", on_delete: :cascade
  add_foreign_key "readable_files", "books", on_delete: :cascade
  add_foreign_key "reading_list_items", "books", on_delete: :cascade
  add_foreign_key "reading_list_items", "reading_lists", on_delete: :cascade
  add_foreign_key "reading_lists", "users", on_delete: :cascade
  add_foreign_key "reading_progresses", "books", on_delete: :cascade
  add_foreign_key "reading_progresses", "users"
  add_foreign_key "reading_sessions", "books", on_delete: :cascade
  add_foreign_key "reading_sessions", "users"
  add_foreign_key "recaps", "books", on_delete: :cascade
  add_foreign_key "recaps", "users", on_delete: :cascade
  add_foreign_key "saved_filters", "users", on_delete: :cascade
  add_foreign_key "sessions", "users"
  add_foreign_key "shared_goal_members", "shared_goals", on_delete: :cascade
  add_foreign_key "shared_goal_members", "users", on_delete: :cascade
  add_foreign_key "shared_goals", "books", on_delete: :cascade
  add_foreign_key "shared_goals", "users", on_delete: :cascade
  add_foreign_key "tonight_refusals", "books", on_delete: :cascade
  add_foreign_key "tonight_refusals", "users", on_delete: :cascade

  # Virtual tables defined in this database.
  # Note that virtual tables may not work with other database engines. Be careful if changing database.
  create_virtual_table "annotation_search_entries", "fts5", ["text", "note", "tokenize='unicode61 remove_diacritics 2'"]
  create_virtual_table "book_search_entries", "fts5", ["title", "authors", "series", "description", "subjects", "body", "book_id UNINDEXED", "tokenize='unicode61 remove_diacritics 2'"]
end
