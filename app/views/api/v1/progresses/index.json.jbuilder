json.data @progresses do |progress|
  json.partial! "api/v1/progresses/progress", progress: progress
end
json.partial! "api/v1/shared/sync_meta", pagy: @pagy, server_time: @server_time
