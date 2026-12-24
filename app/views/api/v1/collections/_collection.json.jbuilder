# Not named `collection`: jbuilder reads that local as a list to render.
json.id record.id
if record.deleted?
  json.deleted true
else
  json.(record, :uuid, :name)
  json.description record.description.presence
  json.book_ids record.collection_books.sort_by(&:id).map(&:book_id)
  json.created_at record.created_at.iso8601(3)
end
json.updated_at record.updated_at.iso8601(3)
