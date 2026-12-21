# Writes a book's metadata into the file itself (Book#write_back_fields: user edits, and confirmed
# corrections when that setting is on), in writable libraries only: the OPF of an EPUB, the
# ComicInfo.xml of a CBZ, the info dictionary of a PDF. CBR, MOBI and AZW3 are never written. The
# original is backed up first and the new file replaces it only once it reads back with the book's
# values. Idempotent: a file that already holds the values is left alone.
class MetadataWriteBackJob < ApplicationJob
  queue_as :analysis
  limits_concurrency to: 1, key: ->(book) { book.library_id }, group: "library_files"

  retry_on Errno::EBUSY, wait: :polynomially_longer, attempts: 3 do |job, _error|
    job.class.mark(job.arguments.first, nil)
  end
  discard_on ActiveJob::DeserializationError
  after_perform { Books::Verification.refresh(arguments.first) }

  class Mismatch < StandardError; end

  WRITERS = { "epub" => "Epub::MetadataWriter", "cbz" => "Comics::ComicInfoWriter", "pdf" => "Pdf::InfoWriter" }.freeze

  # The writer class for this book's format, or nil.
  def self.writer(book) = WRITERS[book.format]&.constantize

  # Whether this book has values to write into a file SnugRead may change.
  def self.eligible?(book)
    writer = writer(book)
    book.library.writable? && writer && !book.failed? && !book.missing? && book.removed_at.nil? && writer.fields_for(book).any?
  end

  # Transient state shown on the book page: "pending" while queued, "drm" for a protected file.
  def self.state(book) = Rails.cache.read([ "write_back", book.id ])

  def self.mark(book, state)
    state ? Rails.cache.write([ "write_back", book.id ], state, expires_in: (1.day if state == "pending")) : Rails.cache.delete([ "write_back", book.id ])
    broadcast(book)
  end

  def self.broadcast(book)
    Turbo::StreamsChannel.broadcast_replace_to [ book, :file_status ], target: ActionView::RecordIdentifier.dom_id(book, :file_status),
      partial: "books/file_status", locals: { book: }
  end

  def perform(book)
    return finish(book, nil) unless self.class.eligible?(book)

    path = book.absolute_path
    return finish(book, nil) unless File.file?(path)
    return changed_on_disk(book) unless FileBackups.sha256(path) == book.checksum

    writer = self.class.writer(book)
    fields = writer.pending(path, book)
    return finish(book, nil) if fields.empty?

    backup = FileBackups.protect!(path, reason: "write_back", details: { fields: }) do |temp|
      writer.call(path, temp, book, fields:)
      verify!(writer, temp, book)
    end
    backup.update!(book: book)
    # The history lines this write put into the file point at the original, to restore it.
    book.book_changes.where(file_backup_id: nil).where.not(source: %w[ file path ]).update_all(file_backup_id: backup.id)
    refresh(book, path)
    finish(book, nil)
  rescue Errno::EBUSY
    raise
  rescue Extractors::DrmProtected
    Rails.logger.warn("MetadataWriteBackJob: book #{book.id} is protected, never modified")
    finish(book, "drm")
  rescue StandardError
    finish(book, nil)
    raise
  end

  private

  # The file changed outside SnugRead: the scan re-analyzes it (locked fields stay) and a new edit writes again.
  def changed_on_disk(book)
    LibraryScanJob.perform_later(book.library)
    finish(book, nil)
  end

  # What was written must read back as the book says; anything else aborts before the rename.
  def verify!(writer, temp, book)
    wrong = writer.pending(temp, book)
    raise Mismatch, "written file differs from the book: #{wrong.join(', ')}" if wrong.any?
  end

  # What the scanner compares, so the next scan sees no change.
  def refresh(book, path)
    stat = File.stat(path)
    book.update!(checksum: FileBackups.sha256(path), file_size: stat.size, file_mtime: stat.mtime.floor(6))
  end

  def finish(book, state) = self.class.mark(book, state)
end
