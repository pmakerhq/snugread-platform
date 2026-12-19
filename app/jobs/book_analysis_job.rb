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

    book.analyzing = true
    result = Extractors.for(book.format)&.call(book.absolute_path)
    book.assign_metadata(result, source: "file") if result
    book.update!(status: :ready, error_message: nil, analyzed_at: Time.current)
    BookOrganizeJob.perform_later(book) if book.library.managed?
  rescue *TRANSIENT_ERRORS
    raise
  rescue Extractors::UnreadableFile => e
    # Stable i18n key, translated at display time by Book#error_reason.
    book.update!(status: :failed, error_message: "extractors.errors.#{e.key}", analyzed_at: Time.current)
  rescue StandardError => e
    book.update!(status: :failed, error_message: "#{e.class}: #{e.message}".truncate(500), analyzed_at: Time.current)
  ensure
    result&.cover&.fetch(:io)&.close
    book.analyzing = false
  end
end
