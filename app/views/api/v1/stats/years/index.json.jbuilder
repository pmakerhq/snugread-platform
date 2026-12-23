json.data @years do |year|
  json.year year
  json.current year == Time.zone.today.year
end
