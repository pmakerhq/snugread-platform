# The file native clients read. EPUB, PDF and CBZ books are read as they are; the other formats are converted on request
# (CBR to CBZ, MOBI and AZW3 to EPUB) by ReadableFileJob, into storage/cache/readable/ (disposable, cleaned by
# ComicCacheCleanupJob, also after each conversion). The book file itself is never touched. See docs/decisions/0003-readable-files.md.
# == Schema Information
#
# Table name: readable_files
#
#  id              :integer          not null, primary key
#  checksum        :string(64)
#  error_code      :string
#  error_message   :string
#  file_size       :bigint
#  source_checksum :string(64)       not null
#  status          :string           default("not_converted"), not null
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  book_id         :integer          not null
#
# Indexes
#
#  index_readable_files_on_book_id  (book_id) UNIQUE
#
# Foreign Keys
#
#  book_id  (book_id => books.id) ON DELETE => cascade
#
class ReadableFile < ApplicationRecord
  # A conversion still pending after this long was lost (killed worker): the next request starts it again.
  LOST_AFTER = 15.minutes

  belongs_to :book

  enum :status, { not_converted: "not_converted", pending: "pending", ready: "ready", failed: "failed" }, validate: true

  validates :source_checksum, presence: true

  def self.cache_root = Rails.root.join("storage/cache/readable")

  # Current state for a book, never written here: a row about an older version of the book file, or whose converted
  # file was cleaned from the cache, counts as not converted.
  def self.for(book)
    source = { book:, source_checksum: book.checksum }
    return new(**source, status: :ready, checksum: book.checksum, file_size: book.file_size) if book.readable_format == book.format

    row = find_by(book:)
    row&.current? ? row : new(source)
  end

  # Starts the conversion unless it is done or running; a failed one is tried again. Safe to repeat.
  def self.request_for(book)
    file = self.for(book)
    return file if file.ready? || (file.pending? && file.updated_at > LOST_AFTER.ago)

    create_or_find_by!(book:) { _1.source_checksum = book.checksum }.tap do |row|
      row.update!(source_checksum: book.checksum, status: :pending, checksum: nil, file_size: nil, error_code: nil, error_message: nil, updated_at: Time.current)
      ReadableFileJob.perform_later(book)
    end
  end

  def current? = source_checksum == book.checksum && (!ready? || path.present?)

  def format = book.readable_format

  def converted? = format != book.format

  # Why it failed, in the current language. The few messages that name an entry or a limit stay as stored, in English.
  def error_reason
    I18n.t(error_code, scope: "extractors.errors", default: error_message)
  rescue I18n::MissingInterpolationArgument
    error_message
  end

  # Path to serve: the book file, or the converted file when it is in the cache.
  def path
    return book.readable_path unless converted?

    cache_path.to_s if cache_path.file?
  end

  # Per book: identical sources can convert to different bytes, and each row describes its own file.
  def cache_path = self.class.cache_root.join("#{book_id}-#{source_checksum}.#{format}")

  # The modification time of a cached file is its last access (ComicCacheCleanupJob).
  def record_access
    FileUtils.touch(cache_path, nocreate: true) if converted?
  end

  # Runs the conversion (ReadableFileJob). The result only appears in the cache once complete.
  def convert!
    self.class.cache_root.mkpath
    Dir.mktmpdir("tmp-", self.class.cache_root) do |dir|
      output = File.join(dir, "output")
      (book.format_cbr? ? Comics::CbzWriter : Epub::MobiConverter).call(book, output)
      attributes = { status: :ready, checksum: Digest::SHA256.file(output).hexdigest, file_size: File.size(output) }
      File.rename(output, cache_path)
      update!(attributes)
    end
  end
end
