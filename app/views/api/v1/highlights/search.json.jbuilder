json.data @highlights do |highlight|
  json.partial! "api/v1/highlights/highlight", highlight: highlight
end
json.partial! "api/v1/shared/pagination", pagy: @pagy
