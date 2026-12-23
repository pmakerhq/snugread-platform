json.book_id read_status.book_id
if read_status.deleted?
  json.deleted true
else
  json.status read_status.status
  json.finished_at read_status.finished_at&.iso8601(3)
end
json.updated_at read_status.updated_at.iso8601(3)
