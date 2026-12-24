json.data @books do |book|
  json.id book.id
  json.title book.title.presence || File.basename(book.relative_path, ".*")
  json.authors book.book_authors do |book_author|
    json.id book_author.author_id
    json.name book_author.author.name
    json.sort_name book_author.author.sort_name
    json.role book_author.role
  end
  json.partial! "api/v1/shared/cover", book: book
  json.seconds book.seconds.to_i
end
json.partial! "api/v1/shared/pagination", pagy: @pagy
