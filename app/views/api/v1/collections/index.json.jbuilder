json.data @collections do |collection|
  json.partial! "api/v1/collections/collection", record: collection
end
json.partial! "api/v1/shared/sync_meta", pagy: @pagy, server_time: @server_time
