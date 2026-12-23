json.book_id @book.id
json.running @book.activity == "enriching"
json.enriched_at @book.enriched_at&.iso8601(3)
