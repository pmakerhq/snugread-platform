# Repairs the fixable defects of one EPUB (see Epub::Repair) in a writable library. The original
# is backed up first and the new file replaces it only once it re-parses with the extractor.
class EpubRepairJob < ApplicationJob
  queue_as :requested
  limits_concurrency to: 1, key: ->(book, _user = nil) { book.library_id }, group: "library_files"

  retry_on(Errno::EBUSY, wait: :polynomially_longer, attempts: 3) { |job, _error| job.give_up(job.arguments.first) }
  discard_on ActiveJob::DeserializationError

  class InvalidResult < StandardError; end

  # Problems only a human can settle: the repair would be a guess.
  UNFIXABLE = %w[ missing_language ].freeze

  # What a repair can do for these issues of `book`.
  def self.fixable(issues, book) = issues.reject { UNFIXABLE.include?(_1.code) && book.language.blank? }

  def perform(book, user = nil)
    repair = book.epub_repairs.pending.first || book.epub_repairs.create!(user: user)
    broadcast(repair)
    run(book, repair)
  rescue Errno::EBUSY, *LOCK_ERRORS
    raise
  rescue Extractors::DrmProtected
    finish(repair, "failed", error_message: "epub_repairs.errors.protected")
  rescue InvalidResult
    finish(repair, "failed", error_message: "epub_repairs.errors.invalid_result")
  rescue Extractors::UnreadableFile, Epub::Package::Error => e
    finish(repair, "failed", error_message: "epub_repairs.errors.unreadable") if repair
    Rails.logger.info("EpubRepairJob: book #{book.id}: #{e.message}")
  rescue StandardError => e
    finish(repair, "failed", error_message: "#{e.class}: #{e.message}".truncate(500)) if repair
  end

  # Retries exhausted: the file stayed locked.
  def give_up(book)
    repair = book.epub_repairs.pending.first or return
    finish(repair, "failed", error_message: "epub_repairs.errors.busy")
  end

  private

  def run(book, repair)
    return finish(repair, "skipped_read_only") unless book.library.writable?
    return finish(repair, "failed", error_message: "epub_repairs.errors.not_epub") unless book.format_epub?

    path = book.absolute_path
    return finish(repair, "failed", error_message: "epub_repairs.errors.changed") unless File.file?(path) && FileBackups.sha256(path) == book.checksum

    Extractors::Epub.call(path)
    issues = Epub::Diagnosis.call(path)
    fixable = self.class.fixable(issues, book)
    return finish(repair, "nothing_to_fix", issues_before: issues.map(&:to_h), remaining: issues.map(&:to_h)) if fixable.empty?

    result = nil
    backup = FileBackups.protect!(path, reason: "repair", details: { issues: fixable.map(&:code).tally }) do |temp|
      result = Epub::Repair.call(path, output: temp, language: book.language)
      Extractors::Epub.call(temp)
    rescue Extractors::UnreadableFile
      raise InvalidResult
    end
    backup.update!(book: book)
    refresh(book, path)
    finish(repair, "repaired", issues_before: issues.map(&:to_h), fixes: result[:fixes].map(&:to_h), remaining: result[:remaining].map(&:to_h), file_backup: backup)
    BookAnalysisJob.perform_later(book)
  end

  # What the scanner compares, so the next scan sees no change.
  def refresh(book, path)
    stat = File.stat(path)
    book.update!(checksum: FileBackups.sha256(path), file_size: stat.size, file_mtime: stat.mtime.floor(6))
  end

  def finish(repair, status, **attributes)
    repair.update!(status:, **attributes)
    broadcast(repair)
  end

  def broadcast(repair)
    book = repair.book
    Turbo::StreamsChannel.broadcast_replace_to [ book, :epub_repair ], target: ActionView::RecordIdentifier.dom_id(book, :epub_repair),
      partial: "epub_repairs/panel", locals: { book:, repair: }
  end
end
