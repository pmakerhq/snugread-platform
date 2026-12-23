json.data @api_tokens do |api_token|
  json.(api_token, :id, :name)
  json.current api_token == Current.api_token
  json.created_at api_token.created_at.iso8601(3)
  json.last_used_at api_token.last_used_at&.iso8601(3)
  json.revoked_at api_token.revoked_at&.iso8601(3)
end
json.partial! "api/v1/shared/pagination", pagy: @pagy
