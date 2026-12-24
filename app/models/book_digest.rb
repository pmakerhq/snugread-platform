# How KOReader names a document: the partial MD5 of its file, or the MD5 of its file name. A book keeps
# the digests of its earlier files and names, because the copy on a device does not change when SnugRead
# rewrites or renames its own (docs/decisions/0005-koreader-sync.md).
# == Schema Information
#
# Table name: book_digests
#
#  id         :integer          not null, primary key
#  digest     :string(32)       not null
#  kind       :string           not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  book_id    :integer          not null
#
# Indexes
#
#  index_book_digests_on_book_id_and_kind_and_digest  (book_id,kind,digest) UNIQUE
#  index_book_digests_on_digest                       (digest)
#
# Foreign Keys
#
#  book_id  (book_id => books.id) ON DELETE => cascade
#
class BookDigest < ApplicationRecord
  SAMPLE_BYTES = 1024
  # Offsets KOReader samples (util.partialMD5 in frontend/util.lua): lshift(1024, 2 * i) for i in -1..10.
  # LuaJIT shifts by the low 5 bits, so the first one is not 256: 1024 << 30 overflows to 0.
  SAMPLE_OFFSETS = [ 0, *(0..10).map { 1024 << (2 * it) } ].freeze

  belongs_to :book

  enum :kind, { file: "file", name: "name" }, validate: true, scopes: false

  validates :digest, format: { with: /\A\h{32}\z/ }

  class << self
    # Identifies the file, it protects nothing: the protocol imposes MD5.
    def of_file(path)
      md5 = OpenSSL::Digest.new("MD5")
      File.open(path, "rb") do |file|
        SAMPLE_OFFSETS.each do |offset|
          file.seek(offset)
          md5 << file.read(SAMPLE_BYTES).to_s # nothing past the end
        end
      end
      md5.hexdigest
    end

    def of_name(path) = OpenSSL::Digest::MD5.hexdigest(File.basename(path))

    # Adds what the book's file is called and holds now, next to what is already known. A file that
    # cannot be read adds nothing.
    def record(book, paths: [ book.readable_path ].compact)
      rows = [ { book_id: book.id, kind: "name", digest: of_name(book.relative_path) } ]
      paths.each do |path|
        rows << { book_id: book.id, kind: "file", digest: of_file(path) }
      rescue SystemCallError => e
        Rails.logger.info("BookDigest: book #{book.id} not read: #{e.class}")
      end
      insert_all(rows.uniq)
    end

    # The book a digest stands for. Copies of one file share it: the one this user reads comes first. Two
    # books that only share a file name ("Volume 1.epub") cannot be told apart, so neither matches.
    def book_for(user, digest)
      matches = where(digest:).includes(:book).merge(Book.browsable).references(:book).to_a
      books = matches.sort_by { |match| [ -match.updated_at.to_f, match.id ] }.map(&:book).uniq
      return books.first if books.one?
      return if books.empty? || matches.none?(&:file?)

      read = user.reading_progresses.where(book: books).order(Arel.sql("#{ReadingProgress::READ_AT} DESC")).pick(:book_id)
      books.find { it.id == read } || books.first
    end
  end
end
