json.data @authors do |author|
  json.partial! "api/v1/authors/author", author: author
end
json.partial! "api/v1/shared/pagination", pagy: @pagy
