json.data @goals do |goal|
  json.partial! "api/v1/shared_goals/goal", goal: goal
end
json.partial! "api/v1/shared/pagination", pagy: @pagy
