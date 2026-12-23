json.data @books do |book|
  json.partial! "api/v1/books/book", book: book
end
json.partial! "api/v1/shared/sync_meta", pagy: @pagy, server_time: @server_time
