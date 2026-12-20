# Completes a book's blank metadata from public sources (Enrichment::Run). One lookup at a time
# instance-wide; rate limits and outages are retried, never marking the book as failed. Organizes
# the file of a managed library once done, found or not: the analysis leaves that to this job.
class MetadataEnrichmentJob < ApplicationJob
  queue_as :enrichment
  limits_concurrency to: 1, key: "metadata_enrichment"

  ATTEMPTS = 5

  retry_on Enrichment::RateLimited, Enrichment::TemporaryError, wait: :polynomially_longer, attempts: ATTEMPTS do |job, error|
    Rails.logger.warn("Metadata enrichment gave up for book #{job.arguments.first}: #{error.message}")
    if (book = Book.find_by(id: job.arguments.first))
      job.finish(book, 0)
    end
  end
  discard_on ActiveRecord::RecordNotFound

  def perform(book_id)
    book = Book.find(book_id)
    book.track(:enriching)
    finish(book, Enrichment::Run.call(book))
  rescue Enrichment::RateLimited => e
    # Retry-After beats the default backoff.
    raise unless e.retry_after && executions < ATTEMPTS

    retry_job(wait: e.retry_after.clamp(1, 1.hour), error: e)
  rescue Enrichment::TemporaryError, ActiveRecord::RecordNotFound
    raise
  rescue StandardError => e
    # Never leaves the book stuck on "Looking up…" nor unorganized.
    Rails.logger.error("Metadata enrichment failed for book #{book_id}: #{e.class}: #{e.message}")
    finish(book, 0) if book
  end

  # Done, found or not: the automatic pass must not loop and the page must leave "Looking up…".
  def finish(book, completed)
    book.update!(enriched_at: Time.current, activity: nil)
    broadcast(book, completed)
    BookOrganizeJob.perform_later(book) if book.library.managed?
  end

  def broadcast(book, completed)
    Turbo::StreamsChannel.broadcast_replace_to [ book, :metadata ], target: ActionView::RecordIdentifier.dom_id(book, :enrichment),
      partial: "books/enrichment", locals: { book: book, completed: completed }
    Turbo::StreamsChannel.broadcast_refresh_to [ book, :metadata ]
  end
end
