json.(group, :id, :kind, :resolution, :kept_book_id)
json.resolved_at group.resolved_at&.iso8601(3)
json.updated_at group.updated_at.iso8601(3)
json.books books do |book|
  json.partial! "api/v1/shared/book_file", book: book
end
