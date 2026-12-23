json.kept_book_id @book.id
json.trashed_book_ids @trashed.map(&:id)
json.skipped_book_ids @skipped.map(&:id)
