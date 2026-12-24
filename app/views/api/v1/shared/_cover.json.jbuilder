# The version changes with the image: clients can keep a cover for as long as its URL stays the same.
if book&.cover&.attached?
  version = book.cover.blob_id
  json.cover({ full_url: cover_api_v1_book_url(book, v: version), medium_url: cover_api_v1_book_url(book, size: "medium", v: version),
               thumb_url: cover_api_v1_book_url(book, size: "thumb", v: version) })
else
  json.cover nil
end
