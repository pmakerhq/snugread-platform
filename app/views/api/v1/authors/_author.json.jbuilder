json.(author, :id, :name, :sort_name)
json.books_count @counts.fetch(author.id, 0)
