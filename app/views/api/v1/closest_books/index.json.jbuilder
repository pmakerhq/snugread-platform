json.by @search.by
json.data @search.matches do |match|
  json.book { json.partial! "api/v1/books/book", book: match.book }
  json.kind match.kind
  json.text match.text&.delete(BookSearchEntry::MARK_START + BookSearchEntry::MARK_END)
  json.section match.section
end
