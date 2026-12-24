json.data @fits do |fit|
  json.book { json.partial! "api/v1/books/book", book: fit.book }
  json.kind fit.kind
  json.text fit.to_s
  json.(fit, :count, :minutes, :measured)
end
