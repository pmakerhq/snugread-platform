json.(record, :id, :name, :sort_name)
json.books_count @counts.fetch(record.id, 0)
first = @first_volumes[record.id]
json.cover first&.cover&.attached? ? { full_url: cover_api_v1_book_url(first), thumb_url: cover_api_v1_book_url(first, size: "thumb") } : nil
