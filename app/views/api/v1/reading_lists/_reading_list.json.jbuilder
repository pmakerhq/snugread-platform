json.id reading_list.id
if reading_list.deleted?
  json.deleted true
else
  json.(reading_list, :uuid, :name)
  json.description reading_list.description.presence
  json.book_ids reading_list.reading_list_items.map(&:book_id)
  json.created_at reading_list.created_at.iso8601(3)
end
json.updated_at reading_list.updated_at.iso8601(3)
