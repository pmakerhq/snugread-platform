# Completes a book's blank metadata from public sources (Enrichment::Run). One lookup at a time
# instance-wide. A rate-limited provider cools down and is skipped (Enrichment.cool_down); the job
# finishes with what the others found. Only when no provider could be asked is the book looked up
# again, once its earliest cooldown ends, for at most ROUNDS more times; meanwhile it shows as ready.
# Organizes the file of a managed library once done, found or not: the analysis leaves that to this job.
class MetadataEnrichmentJob < ApplicationJob
  queue_as :enrichment
  limits_concurrency to: 1, key: "metadata_enrichment"

  ROUNDS = 3

  discard_on ActiveRecord::RecordNotFound

  def perform(book_id, round = 0)
    return if superseded?(book_id, round)

    Rails.cache.write(token_key(book_id), job_id, expires_in: 1.day)
    book = Book.find(book_id)
    book.track(:enriching)
    finish(book, Enrichment::Run.call(book))
  rescue Enrichment::Unavailable => e
    if round < ROUNDS
      later(book, e.retry_at, round + 1)
    else
      Rails.logger.warn("Metadata enrichment gave up for book #{book_id}: #{e.message}")
      finish(book, 0)
    end
  rescue ActiveRecord::RecordNotFound, *LOCK_ERRORS # a locked database is retried (ApplicationJob)
    raise
  rescue StandardError => e
    # Never leaves the book stuck on "Looking up…" nor unorganized.
    Rails.logger.error("Metadata enrichment failed for book #{book_id}: #{e.class}: #{e.message}")
    finish(book, 0) if book
  end

  # Books left on "Looking up…" while their job waited out a rate limit, before providers cooled down
  # one by one. Their pending jobs run with the new behaviour; the step shows again once they start.
  def self.release_stalled_books
    Book.where(activity: "enriching").update_all(activity: nil)
  end

  # Books imported before they were identified from their own pages and cover: no ISBN and a title from the
  # file name, or none. Looked up once more, on upgrade (idempotent: a found ISBN is kept, a lookup
  # only fills blanks).
  def self.identify_unidentified_books
    return unless Enrichment.auto?

    Book.browsable.where(isbn: nil).where("json_extract(metadata_sources, '$.title') IS NULL OR json_extract(metadata_sources, '$.title') = 'path'")
        .in_batches(of: 500) { |batch| ActiveJob.perform_all_later(batch.ids.map { new(_1) }) }
  end

  # Done, found or not: the automatic pass must not loop and the page must leave "Looking up…".
  def finish(book, completed)
    book.update!(enriched_at: Time.current, activity: nil)
    broadcast(book, completed)
    Books::Verification.refresh(book)
    # Corrections reach the file before it is organized (both jobs run one at a time per library).
    MetadataWriteBackJob.perform_later(book) if Setting.write_corrections? && book.library.writable? && MetadataWriteBackJob.writer(book)
    BookOrganizeJob.perform_later(book) if book.library.managed?
  end

  private

  # One waiting lookup per book: a newer job for the same book (a click, a re-analysis) supersedes it.
  def later(book, retry_at, round)
    job = self.class.set(wait_until: [ retry_at, 1.minute.from_now ].max).perform_later(book.id, round)
    Rails.cache.write(token_key(book.id), job.job_id, expires_in: 1.day)
    book.track(nil)
    broadcast(book, nil)
  end

  def superseded?(book_id, round)
    token = Rails.cache.read(token_key(book_id)) if round.positive?
    token.present? && token != job_id
  end

  def token_key(book_id) = [ "enrichment/job", book_id ]

  def broadcast(book, completed)
    Turbo::StreamsChannel.broadcast_replace_to [ book, :metadata ], target: ActionView::RecordIdentifier.dom_id(book, :enrichment),
      partial: "books/enrichment", locals: { book: book, completed: completed }
    Turbo::StreamsChannel.broadcast_refresh_to [ book, :metadata ]
  end
end
