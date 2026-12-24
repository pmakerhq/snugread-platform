if (suggestion = @tonight.suggestion)
  json.suggestion do
    json.book { json.partial! "api/v1/books/book", book: suggestion.book }
    json.reason do
      json.code suggestion.reason.code
      json.text suggestion.reason.to_s
    end
  end
else
  json.suggestion nil
end
json.refused @tonight.refused?
