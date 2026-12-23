json.data @reading_lists do |reading_list|
  json.partial! "api/v1/reading_lists/reading_list", reading_list: reading_list
end
json.partial! "api/v1/shared/sync_meta", pagy: @pagy, server_time: @server_time
