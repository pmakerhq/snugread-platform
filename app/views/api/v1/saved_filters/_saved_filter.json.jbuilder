filter = saved_filter.filter
json.(saved_filter, :id, :name)
json.filter do
  json.(filter, :library_ids, :author_id, :series_id, :tag_id, :language, :formats, :length, :status, :has_cover, :added_since,
          :added_until, :published_from, :published_to)
  json.sort filter.effective_sort
  json.direction filter.effective_direction
end
json.stale filter.stale?.present?
json.created_at saved_filter.created_at.iso8601(3)
json.updated_at saved_filter.updated_at.iso8601(3)
