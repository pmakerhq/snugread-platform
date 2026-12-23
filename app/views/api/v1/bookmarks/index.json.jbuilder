json.data @bookmarks do |bookmark|
  json.partial! "api/v1/bookmarks/bookmark", bookmark: bookmark
end
json.partial! "api/v1/shared/sync_meta", pagy: @pagy, server_time: @server_time
