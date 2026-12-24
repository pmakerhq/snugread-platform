steps = local_assigns[:steps]
json.assistant do
  json.available Setting.reading_assistant?
  json.askable askable
  json.status request&.waiting? ? "waiting" : (request.status if askable && request&.gave_up?) || "idle"
  json.retry_at((request.retry_at&.iso8601 if request&.waiting?))
  json.done steps&.first
  json.total steps&.last
end
