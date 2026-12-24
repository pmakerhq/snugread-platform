json.book_id progress.book_id
json.locator progress.locator
json.percentage progress.percentage.to_f
json.device_name progress.device_name
json.read_at progress.read_at.iso8601(3)
json.updated_at progress.updated_at.iso8601(3)
