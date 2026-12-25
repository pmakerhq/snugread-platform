json.data @books do |book|
  json.book { json.partial! "api/v1/books/book", book: book }
  json.passages @passages[book.id]
end
json.partial! "api/v1/shared/pagination", pagy: @pagy
