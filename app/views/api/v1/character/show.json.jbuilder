request = @characters.request(@name)
answered = request&.covered_by?(@characters.text)
json.name @name.label
json.full_name @name.full
json.also_written @characters.relatives(@name)
json.description answered ? request.answer : nil
json.partial! "api/v1/shared/assistant", request:, askable: Setting.reading_assistant? && @all.any?
json.data @passages do |passage|
  json.book_id passage.book.id
  json.chapter passage.section
  json.(passage, :page, :text)
end
json.partial! "api/v1/shared/pagination", pagy: @pagy
