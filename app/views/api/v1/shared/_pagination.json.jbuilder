json.meta do
  json.next_cursor pagy.next&.to_s
  json.per_page pagy.limit
end
