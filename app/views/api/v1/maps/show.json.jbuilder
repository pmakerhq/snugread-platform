json.columns LibraryMap::COLUMNS
json.data @places do |place|
  json.(place, :id, :name, :subjects, :row, :column, :books_count, :read_count)
  json.book_ids place.books.map(&:id)
  json.close_to place.close_to.map(&:id)
end
