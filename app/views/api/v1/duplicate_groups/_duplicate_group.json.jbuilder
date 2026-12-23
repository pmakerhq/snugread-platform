json.(group, :id, :kind, :resolution, :kept_book_id)
json.resolved_at group.resolved_at&.iso8601(3)
json.updated_at group.updated_at.iso8601(3)
json.books group.books.includes(:library).with_api_data.order(:id) do |book|
  json.partial! "api/v1/shared/book_file", book: book
end
