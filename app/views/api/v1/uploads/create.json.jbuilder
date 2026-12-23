json.status @result.status
json.message @result.message
json.book do
  json.partial! "api/v1/books/book", book: @result.book
end
