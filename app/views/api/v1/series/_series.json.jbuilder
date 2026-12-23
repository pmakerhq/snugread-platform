json.(record, :id, :name, :sort_name)
json.books_count @counts.fetch(record.id, 0)
json.partial! "api/v1/shared/cover", book: @first_volumes[record.id]
