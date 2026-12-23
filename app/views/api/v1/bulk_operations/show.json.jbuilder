json.id @bulk_operation.id
json.operation @bulk_operation.action
json.status @bulk_operation.status
json.book_count @bulk_operation.book_ids.size
json.(@bulk_operation, :succeeded_count, :failed_count)
json.failures @bulk_operation.failures do |failure|
  json.book_id failure["book_id"]
  json.title failure["title"]
  json.error failure["error"]
end
json.finished_at @bulk_operation.finished_at&.iso8601(3)
json.created_at @bulk_operation.created_at.iso8601(3)
