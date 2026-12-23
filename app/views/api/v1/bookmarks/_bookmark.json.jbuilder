json.id bookmark.id
if bookmark.deleted?
  json.deleted true
else
  json.(bookmark, :uuid, :book_id, :locator, :label)
  json.created_at bookmark.created_at.iso8601(3)
end
json.updated_at bookmark.updated_at.iso8601(3)
