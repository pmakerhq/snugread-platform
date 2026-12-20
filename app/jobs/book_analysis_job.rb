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
    book.track(:analyzing)
    result = Extractors.for(book.format)&.call(book.absolute_path)
    book.track(:extracting_cover) if result&.cover
    book.assign_metadata(result, source: "file") if result
    count_words(book) # before the path: an image-only PDF is named like a comic
    book.assign_metadata(path_inference(book), source: "path")
    enrich = Enrichment.auto? && book.enriched_at.nil?
    book.update!(status: :ready, activity: (:enriching if enrich), error_message: nil, analyzed_at: Time.current)
    ComicPageHashJob.perform_later(book.id) if book.format.in?(%w[ cbz cbr ])
    # Enrichment organizes the file once done, so a book never lands in "Unknown Author" first.
    if enrich
      MetadataEnrichmentJob.perform_later(book.id)
    elsif book.library.managed?
      BookOrganizeJob.perform_later(book)
    end
    DuplicateDetectionJob.perform_later(book.id)
  rescue *TRANSIENT_ERRORS
    book.track(nil) # back to queued while retry_on waits
    raise
  rescue Extractors::UnreadableFile => e
    # Stable i18n key, translated at display time by Book#error_reason.
    book.update!(status: :failed, activity: nil, error_message: "extractors.errors.#{e.key}", analyzed_at: Time.current)
  rescue StandardError => e
    # Organized while it was read: analyzed again at its new path, never marked failed for it.
    if e.is_a?(Errno::ENOENT) && book.moved? && executions < 3
      book.track(nil)
      return retry_job(wait: 5.seconds)
    end

    book.update!(status: :failed, activity: nil, error_message: "#{e.class}: #{e.message}".truncate(500), analyzed_at: Time.current)
  ensure
    result&.cover&.fetch(:io)&.close
    book.analyzing = false
  end

  # Books analyzed before file names like "Series - Title" were understood: title and nothing else
  # from the path. Re-analyzed once, on upgrade (idempotent: the analysis fixes what it reads).
  def self.reanalyze_path_only_books
    Book.browsable.where("json_extract(metadata_sources, '$.authors') IS NULL OR format = 'pdf'").in_batches(of: 500) do |batch|
      ActiveJob.perform_all_later(batch.map { new(_1) })
    end
  end

  private

  # A path position without a path series would mix two sources: keep it only if the series is not file/user.
  def path_inference(book)
    inferred = Books::PathInference.call(book.relative_path, comic: book.comic_like?,
      known_series: ->(name) { Series.exists?(normalized_name: Series.normalize(name)) },
      known_author: ->(name) { Author.exists?(normalized_name: Author.normalize(name)) })
    return inferred if %w[file user].exclude?(book.metadata_sources["series"]) && book.locked_fields.exclude?("series")

    inferred.with(series: nil, series_position: nil)
  end

  # A counting failure is logged and leaves the counts alone: it never fails the book.
  def count_words(book)
    Books::WordCounter.call(book) if book.format.in?(%w[ epub mobi azw3 pdf ])
  rescue StandardError => e
    Rails.logger.warn("Word count failed for book #{book.id}: #{e.class}: #{e.message}")
  end
end
