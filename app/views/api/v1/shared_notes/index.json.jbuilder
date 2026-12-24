json.data @notes do |note|
  json.extract! note, :id, :author, :text, :note, :locator
end
