json.data @books.select { |book| @flags.key?(book.id) } do |book|
  json.book_id book.id
  json.title book.title.presence || File.basename(book.relative_path, ".*")
  json.pages @flags[book.id], partial: "api/v1/duplicated_pages/page", as: :flag
end
