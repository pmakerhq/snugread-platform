json.data [ *@characters.names.map { [ _1, false ] }, *@characters.earlier_names.map { [ _1, true ] } ] do |name, earlier|
  json.name name.label
  json.full_name name.full
  json.recent name.recent && !earlier
  json.earlier_volume earlier
end
