json.data @saved_filters do |saved_filter|
  json.partial! "api/v1/saved_filters/saved_filter", saved_filter: saved_filter
end
json.partial! "api/v1/shared/pagination", pagy: @pagy
