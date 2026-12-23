json.data @libraries, partial: "api/v1/admin/libraries/library", as: :library
json.partial! "api/v1/shared/pagination", pagy: @pagy
