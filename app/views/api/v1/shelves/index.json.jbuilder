json.data @shelves do |shelf|
  json.id shelf.key
  json.(shelf, :name, :description)
  json.merge! shelf.counts
end
