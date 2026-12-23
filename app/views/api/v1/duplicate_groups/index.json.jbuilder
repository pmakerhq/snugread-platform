json.data @groups do |group|
  json.partial! "api/v1/duplicate_groups/duplicate_group", group: group
end
json.partial! "api/v1/shared/pagination", pagy: @pagy
