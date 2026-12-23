json.(repair, :id, :book_id, :status)
json.book_title repair.book.title
json.error repair.error_reason
json.issues Epub::Issue.wrap(repair.issues_before).map(&:to_h)
json.fixes Epub::Issue.wrap(repair.fixes).map(&:to_h)
json.remaining Epub::Issue.wrap(repair.remaining).map(&:to_h)
json.created_at repair.created_at.iso8601(3)
json.updated_at repair.updated_at.iso8601(3)
