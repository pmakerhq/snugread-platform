books = DuplicateGroup.books_by_group(@groups, Book.preload(:library).with_api_data)
json.data @groups do |group|
  json.partial! "api/v1/duplicate_groups/duplicate_group", group: group, books: books.fetch(group.id)
end
json.partial! "api/v1/shared/pagination", pagy: @pagy
