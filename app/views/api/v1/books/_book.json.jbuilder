if book.removed_at?
  json.id book.id
  json.deleted true
  json.removed_at book.removed_at.iso8601(3)
  json.updated_at book.updated_at.iso8601(3)
else
  json.id book.id
  json.library_id book.library_id
  json.status book.status
  json.title book.title
  json.sort_title book.sort_title
  json.authors book.book_authors do |book_author|
    json.id book_author.author_id
    json.name book_author.author.name
    json.sort_name book_author.author.sort_name
    json.role book_author.role
  end
  json.series book.series && { id: book.series_id, name: book.series.name, sort_name: book.series.sort_name, position: book.series_position&.to_f }
  json.(book, :language, :publisher, :published_on, :isbn, :description)
  json.subjects book.tags.map(&:name)
  json.tags book.tags, :id, :name
  json.(book, :format, :file_size, :checksum, :page_count, :word_count, :estimated_reading_minutes)
  json.locked_fields book.locked_fields
  json.partial! "api/v1/shared/cover", book: book
  json.download_url download_api_v1_book_url(book)
  json.readable_format book.readable_format
  json.readable_file_url api_v1_book_readable_file_url(book)
  json.audiobook_url (api_v1_book_audiobook_url(book) if book.audiobook)
  json.created_at book.created_at.iso8601(3)
  json.updated_at book.updated_at.iso8601(3)
end
