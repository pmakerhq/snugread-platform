json.data @libraries, :id, :name, :slug, :kind
json.partial! "api/v1/shared/pagination", pagy: @pagy
