json.partial! "api/v1/duplicate_groups/duplicate_group", group: @group, books: @group.books.preload(:library).with_api_data.order(:id)
