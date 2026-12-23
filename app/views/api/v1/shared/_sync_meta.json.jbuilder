json.meta do
  json.next_cursor pagy.next
  json.per_page pagy.limit
  json.server_time server_time.iso8601(3)
end
