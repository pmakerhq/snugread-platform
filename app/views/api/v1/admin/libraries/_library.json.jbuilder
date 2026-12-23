json.(library, :id, :name, :slug, :kind, :path)
json.writable library.writable?
json.last_scanned_at library.last_scanned_at&.iso8601(3)
json.book_counts do
  Book.statuses.each_key { |status| json.set! status, @book_counts.fetch([ library.id, status ], 0) }
end
json.created_at library.created_at.iso8601(3)
json.updated_at library.updated_at.iso8601(3)
