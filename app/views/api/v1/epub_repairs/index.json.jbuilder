json.data @repairs do |repair|
  json.partial! "api/v1/epub_repairs/epub_repair", repair: repair
end
json.partial! "api/v1/shared/pagination", pagy: @pagy
