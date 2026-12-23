json.data @books do |book|
  suggestion = book.ai_suggestion
  json.id book.id
  json.partial! "api/v1/shared/book_file", book: book
  json.new_path Books::Review.new_path(book)
  json.suggestion do
    json.title suggestion["title"]
    json.authors Array(suggestion["authors"])
    json.series suggestion["series"]
    json.series_position suggestion["series_position"]&.to_f
    json.language suggestion["language"]
    json.isbn suggestion["isbn"]
    json.publisher suggestion["publisher"]
    json.confidence suggestion["confidence"]
    json.confirmed_by suggestion["confirmed_by"]
  end
end
json.partial! "api/v1/shared/pagination", pagy: @pagy
