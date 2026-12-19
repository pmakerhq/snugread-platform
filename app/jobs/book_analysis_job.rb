# Entry point for metadata extraction. Per-format extractors live in app/services/extractors/
# (Extractors::Epub, ...); a format without one is simply marked ready.
class BookAnalysisJob < ApplicationJob
  queue_as :default

  # Rails surfaces a locked SQLite database as ActiveRecord::StatementTimeout.
  TRANSIENT_ERRORS = [ Errno::EBUSY, ActiveRecord::StatementTimeout, SQLite3::BusyException ].freeze

  retry_on(*TRANSIENT_ERRORS, wait: 5.seconds, attempts: 3)
  discard_on ActiveJob::DeserializationError

  def perform(book)
    return if book.missing?

    extractor = "Extractors::#{book.format.camelize}".safe_constantize
    extractor&.new(book)&.call
    book.update!(status: :ready, error_message: nil)
  rescue *TRANSIENT_ERRORS
    raise
  rescue StandardError => e
    book.update!(status: :failed, error_message: "#{e.class}: #{e.message}".truncate(500))
  end
end
