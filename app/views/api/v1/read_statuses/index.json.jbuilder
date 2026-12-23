json.data @read_statuses do |read_status|
  json.partial! "api/v1/read_statuses/read_status", read_status: read_status
end
json.partial! "api/v1/shared/sync_meta", pagy: @pagy, server_time: @server_time
