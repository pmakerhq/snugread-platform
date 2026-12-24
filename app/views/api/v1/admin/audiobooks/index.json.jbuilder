json.data @audiobooks do |audiobook|
  json.(audiobook, :id, :library_id, :title, :author, :duration, :status, :relative_path)
  json.updated_at audiobook.updated_at.iso8601(3)
end
json.partial! "api/v1/shared/pagination", pagy: @pagy
