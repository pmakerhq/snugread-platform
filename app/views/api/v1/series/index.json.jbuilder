json.data @series do |record|
  json.partial! "api/v1/series/series", record: record
end
json.partial! "api/v1/shared/pagination", pagy: @pagy
