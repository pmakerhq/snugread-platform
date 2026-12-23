json.book do
  json.partial! "api/v1/books/book", book: book
end
json.relative_path book.relative_path
json.writable book.library.writable?
