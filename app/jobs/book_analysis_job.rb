# Entry point for metadata extraction. Per-format extractors live in app/services/extractors/
# (Extractors::Epub, ...); a format without one is simply marked ready.
class BookAnalysisJob < ApplicationJob
  queue_as :analysis

  # Rails surfaces a locked SQLite database as ActiveRecord::StatementTimeout.
  TRANSIENT_ERRORS = [ Errno::EBUSY, ActiveRecord::StatementTimeout, SQLite3::BusyException ].freeze

  retry_on(*TRANSIENT_ERRORS, wait: 5.seconds, attempts: 3)
  # The book was deleted. Not DeserializationError: it also wraps a database locked while the book is
  # loaded, and dropping that job would leave the book pending for good.
  discard_on ActiveRecord::RecordNotFound

  def perform(book)
    return if book.missing?

    book.analyzing = true
    book.track(:analyzing)
    BookDigest.record(book) # the scanner inserts its rows in bulk, without callbacks
    result = Extractors.for(book.format)&.call(book.absolute_path)&.without_junk(filename: book.relative_path)
    book.track(:extracting_cover) if result&.cover
    book.assign_metadata(result, source: "file") if result
    count_words(book) # before the path: an image-only PDF is named like a comic
    book.assign_metadata(path_inference(book), source: "path")
    enrich = Enrichment.auto? && book.enriched_at.nil?
    # A file read despite a defect stays ready and keeps the key as a warning (Book#repairable_pdf?).
    warning = "extractors.errors.#{result.warning}" if result&.warning
    book.update!(status: :ready, activity: (:enriching if enrich), error_message: warning, analyzed_at: Time.current)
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

  # PDFs that failed on a broken cross-reference table before the Poppler fallback existed.
  # Re-analyzed once, on upgrade (idempotent: a still unreadable file fails again).
  def self.reanalyze_malformed_pdfs
    Book.problem_files.where(format: "pdf", error_message: Book::PDF_MALFORMED).in_batches(of: 500) do |batch|
      books = batch.to_a
      batch.update_all(status: "pending", updated_at: Time.current)
      ActiveJob.perform_all_later(books.map { new(_1) })
    end
  end

  # MOBI and AZW3 files whose header was read at the wrong offsets: garbage title and language, no author,
  # no cover, or a failed import. Re-analyzed once, on upgrade (idempotent). The language goes first: a file
  # that declares none would leave the wrong one in place. Fields edited by a user are never touched.
  def self.reanalyze_mobi_books
    books = Book.where(format: %w[ mobi azw3 ])
    books.where("json_extract(metadata_sources, '$.language') = 'file'")
         .update_all("language = NULL, metadata_sources = json_remove(metadata_sources, '$.language')")
    # Without a title or an author, the online lookup asked no provider: it runs again, unless a user set both.
    books.where("json_extract(metadata_sources, '$.title') IS NOT 'user' OR json_extract(metadata_sources, '$.authors') IS NOT 'user'")
         .update_all(enriched_at: nil)
    # Ready books stay ready, so they can be opened while they wait.
    books.ready.where(removed_at: nil).in_batches(of: 500) { |batch| ActiveJob.perform_all_later(batch.map { new(_1) }) }
    books.problem_files.where(error_message: "extractors.errors.mobi_malformed").in_batches(of: 500) do |batch|
      jobs = batch.map { new(_1) }
      batch.update_all(status: "pending", updated_at: Time.current)
      ActiveJob.perform_all_later(jobs)
    end
  end

  # Authors and titles read from files before tool names and placeholders were rejected
  # ("CBZ and CBR to PDF Converter", "Administrator"...). Only file values go: a user edit is never
  # touched. The authors left without books are deleted, and the books are analyzed again: path
  # metadata, enrichment, then organizing fill the gaps. Idempotent.
  def self.drop_junk_file_metadata
    orphan_candidates = []
    books = Book.where(removed_at: nil).includes(book_authors: :author)
      .where("json_extract(metadata_sources, '$.authors') = 'file' OR json_extract(metadata_sources, '$.title') = 'file'")
    books = books.find_each.filter_map do |book|
      sources = book.metadata_sources.dup
      junk = sources["authors"] == "file" ? book.book_authors.select { Extractors.junk_author?(_1.author.name, filename: book.relative_path) } : []
      junk_title = sources["title"] == "file" && Extractors.junk_title?(book.title, filename: book.relative_path)
      next if junk.empty? && !junk_title

      orphan_candidates.concat(junk.map(&:author_id))
      BookAuthor.where(id: junk.map(&:id)).delete_all
      sources.delete("authors") if junk.size == book.book_authors.size
      sources.delete("title") if junk_title
      book.update_columns(metadata_sources: sources, enriched_at: nil, status: "pending")
      book
    end
    Author.where(id: orphan_candidates).where.missing(:book_authors).delete_all
    ActiveJob.perform_all_later(books.map { new(_1) })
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
