json.data @stops.to_a do |stop|
  json.percentage stop.percentage.to_f
  json.title stop.title
end
json.page_count @stops.pages
