json.data @books do |book|
  json.id book.id
  json.partial! "api/v1/shared/book_file", book: book
  json.reason book.error_reason
  json.reason_code book.error_key&.delete_prefix("extractors.errors.")
  # A known key is already translated in the reason; only free text (I/O errors...) adds detail.
  json.detail book.error_key ? nil : book.error_message.presence
  json.repairable book.repairable_pdf? && book.library.writable?
  json.repairing book.live_state == :repairing
  json.analyzed_at book.analyzed_at&.iso8601(3)
end
json.partial! "api/v1/shared/pagination", pagy: @pagy
