json.data @highlights do |highlight|
  json.partial! "api/v1/highlights/highlight", highlight: highlight
end
