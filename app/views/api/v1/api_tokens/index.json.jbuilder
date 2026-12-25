json.data @api_tokens do |api_token|
  json.partial! "api/v1/api_tokens/api_token", api_token: api_token
end
json.partial! "api/v1/shared/pagination", pagy: @pagy
