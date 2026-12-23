json.data @entries do |entry|
  book = entry.book
  json.id entry.id
  json.title Trash.title_for(entry)
  json.book_id book&.id
  json.library_id book&.library_id
  json.path book&.relative_path || entry.original_path
  json.partial! "api/v1/shared/cover", book: book
  json.file_size entry.file_size
  json.removed_at entry.created_at.iso8601(3)
  json.removed_by @removers[entry.details["removed_by_id"]]&.email_address
end
json.meta do
  json.next_cursor @pagy.next
  json.per_page @pagy.limit
  json.total_count Trash.entries.count
  json.total_size Trash.size
  json.retention_days Trash.days
end
