json.id highlight.id
if highlight.deleted?
  json.deleted true
else
  json.(highlight, :uuid, :book_id, :locator, :text, :color, :note, :shared)
  json.created_at highlight.created_at.iso8601(3)
end
json.updated_at highlight.updated_at.iso8601(3)
