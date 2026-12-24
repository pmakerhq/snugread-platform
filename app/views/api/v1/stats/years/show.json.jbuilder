json.year @year.year
json.current @year.current?
json.(@year, :seconds, :books_count, :books_finished)
if (evening = @year.longest_evening)
  json.longest_evening do
    json.(evening, :date, :seconds)
    json.books evening.books, partial: "api/v1/stats/years/book", as: :book
  end
else
  json.longest_evening nil
end
json.authors(@year.authors) { |author| json.(author, :id, :name, :sort_name, :seconds) }
json.finished @year.finished do |finish|
  json.partial! "api/v1/stats/years/book", book: finish.book
  json.finished_on finish.date
end
json.also_read_count @year.also_read_count
json.also_read @year.also_read, partial: "api/v1/stats/years/book", as: :book
json.marked_read_count @year.marked_count
json.marked_read @year.marked, partial: "api/v1/stats/years/book", as: :book
