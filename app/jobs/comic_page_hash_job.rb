# Hashes every image page of a CBZ/CBR (sha256 + dHash) and flags pages repeated inside the archive.
# Detection only: the archive is opened read-only, entry by entry. Idempotent: rows are replaced in
# one transaction. recurring_in_series is computed at read time (ComicPage.recurring_in_series).
class ComicPageHashJob < ApplicationJob
  queue_as :analysis
  queue_with_priority 40

  # A near-duplicate is a page within this Hamming distance of an earlier one.
  MAX_DISTANCE = 4

  retry_on ActiveRecord::StatementTimeout, SQLite3::BusyException, wait: :polynomially_longer, attempts: 5
  discard_on ActiveRecord::RecordNotFound

  def perform(book_id)
    book = Book.find(book_id)
    return unless book.format.in?(%w[ cbz cbr ]) && !book.missing?

    rows = hash_pages(Extractors::ComicArchive.for(book.absolute_path), book)
    flag_repeats(rows)
    now = Time.current
    ComicPage.transaction do
      book.comic_pages.delete_all
      ComicPage.insert_all(rows.map { _1.merge(book_id: book.id, created_at: now, updated_at: now) }) if rows.any?
    end
  rescue Errno::ENOENT => e
    # Organized while it was read: hashed again at its new path. A vanished file is left to the scan.
    return retry_job(wait: 5.seconds) if book.moved? && executions < 3

    Rails.logger.warn("ComicPageHashJob: book #{book_id} skipped: #{e.message}")
  end

  private

  def hash_pages(archive, book)
    rows = []
    archive.pages.each_with_index do |name, index|
      bytes = archive.read_page(name)
      hash = Books::Dhash.call(bytes)
      rows << { position: index + 1, entry_name: name.scrub, sha256: Digest::SHA256.hexdigest(bytes),
                dhash: hash.hash, uniform: hash.uniform, repeated_in_book: false }
    rescue Extractors::UnreadableFile, Vips::Error => e # read_page wraps TooLarge and zip/rar errors
      Rails.logger.warn("Page #{name.scrub.inspect} of book #{book.id} skipped: #{e.class}: #{e.message.truncate(200)}")
    end
    rows
  end

  # Page numbers stay the archive positions even when a corrupt entry was skipped.
  # ponytail: O(n^2) on a few hundred pages; index by dhash prefix if archives grow to many thousands.
  def flag_repeats(rows)
    seen = []
    rows.each do |row|
      next if row[:uniform]

      row[:repeated_in_book] = seen.any? { _1[:sha256] == row[:sha256] || Books::Dhash.distance(_1[:dhash], row[:dhash]) <= MAX_DISTANCE }
      seen << row
    end
  end
end
