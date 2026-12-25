json.book_id @book.id
json.verified @book.verified?
json.verified_at @book.verified_at&.iso8601(3)
json.needs_review @book.needs_review?
