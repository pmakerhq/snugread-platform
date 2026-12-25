# Converts a book into a format native clients read (ReadableFile). Someone is waiting for the file: it runs before
# the analyses of an import.
class ReadableFileJob < ApplicationJob
  queue_as :requested
  queue_with_priority(-10)
  limits_concurrency to: 1, key: ->(book) { book }

  discard_on ActiveJob::DeserializationError

  def perform(book)
    file = book.readable_file
    # Already converted by a repeated request, or the book file changed since.
    return unless file&.pending? && file.current?

    file.convert!
    ComicCacheCleanupJob.new.clean_readable(keep: file.cache_path)
  rescue *LOCK_ERRORS
    raise # retried by ApplicationJob
  rescue Extractors::UnreadableFile => e
    file.update!(status: :failed, error_code: e.key, error_message: e.translate(locale: :en))
  rescue StandardError => e
    # Organized while it was read: converted again from its new path.
    return retry_job(wait: 5.seconds) if e.is_a?(Errno::ENOENT) && book.moved? && executions < 3

    Rails.logger.error("Conversion of book #{book.id} failed: #{e.class}: #{e.message.truncate(500)}")
    file.update!(status: :failed, error_code: "conversion_failed", error_message: I18n.t("extractors.errors.conversion_failed", locale: :en))
  end
end
