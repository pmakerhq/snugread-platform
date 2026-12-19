# Writes the metadata an admin edited into the EPUB itself (see Epub::MetadataWriter), in writable
# libraries only. The original is backed up first and the new file replaces it only once it reads back
# with the edited values. Idempotent: a file that already holds the values is left alone.
class MetadataWriteBackJob < ApplicationJob
  queue_as :default
  limits_concurrency to: 1, key: ->(book) { book.library_id }, group: "library_files"

  retry_on Errno::EBUSY, wait: :polynomially_longer, attempts: 3 do |job, _error|
    job.class.mark(job.arguments.first, nil)
  end
  discard_on ActiveJob::DeserializationError

  class Mismatch < StandardError; end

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
    return finish(book, nil) unless eligible?(book)

    path = book.absolute_path
    return finish(book, nil) unless File.file?(path)
    return changed_on_disk(book) unless FileBackups.sha256(path) == book.checksum

    fields = Epub::MetadataWriter.pending(path, book)
    return finish(book, nil) if fields.empty?

    backup = FileBackups.protect!(path, reason: "write_back", details: { fields: }) do |temp|
      Epub::MetadataWriter.call(path, temp, book, fields:)
      verify!(temp, book)
    end
    backup.update!(book: book)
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

  def eligible?(book)
    book.library.writable? && book.format_epub? && !book.failed? && !book.missing? && book.removed_at.nil? &&
      Epub::MetadataWriter.fields_for(book).any?
  end

  # The file changed outside SnugRead: the scan re-analyzes it (locked fields stay) and a new edit writes again.
  def changed_on_disk(book)
    LibraryScanJob.perform_later(book.library)
    finish(book, nil)
  end

  # What was written must read back as the book says; anything else aborts before the rename.
  def verify!(temp, book)
    wrong = Epub::MetadataWriter.pending(temp, book)
    raise Mismatch, "written file differs from the book: #{wrong.join(', ')}" if wrong.any?
  end

  # What the scanner compares, so the next scan sees no change.
  def refresh(book, path)
    stat = File.stat(path)
    book.update!(checksum: FileBackups.sha256(path), file_size: stat.size, file_mtime: stat.mtime.floor(6))
  end

  def finish(book, state) = self.class.mark(book, state)
end
