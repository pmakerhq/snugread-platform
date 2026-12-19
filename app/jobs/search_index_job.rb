# Keeps the full-text index (book_search_entries) in sync with a book: metadata columns plus extracted
# body text. Idempotent: the row is replaced in one short transaction keyed by rowid. The body is only
# re-read from the file when the file changed since the last indexing; a metadata change reuses it.
class SearchIndexJob < ApplicationJob
  queue_as :search
  # Lowest priority: Solid Queue runs smaller numbers first, so indexing never starves analysis.
  queue_with_priority 50

  # Body text kept per book (characters); the rest stays searchable by metadata only.
  MAX_BODY_CHARS = 2_000_000

  # Rails surfaces a locked SQLite database as ActiveRecord::StatementTimeout.
  retry_on ActiveRecord::StatementTimeout, SQLite3::BusyException, wait: :polynomially_longer, attempts: 5

  # A destroyed or non browsable book loses its row; nothing else to do.
  def perform(book_id)
    book = Book.find_by(id: book_id)
    unless book&.browsable?
      BookSearchEntry.delete_for(book_id)
      book&.update_columns(search_indexed_at: nil)
      return
    end

    BookSearchEntry.replace(book.id, metadata(book), body: (extract_body(book) if body_stale?(book)))
    book.update_columns(search_indexed_at: Time.current)
  end

  private

  def body_stale?(book)
    book.search_indexed_at.nil? || book.search_indexed_at <= book.file_mtime || !BookSearchEntry.indexed?(book.id)
  end

  def extract_body(book)
    body = +""
    Books::TextExtractor.each_chunk(book) do |chunk|
      body << chunk << "\n"
      break if body.length >= MAX_BODY_CHARS
    end
    body.first(MAX_BODY_CHARS)
  end

  def metadata(book)
    {
      "title" => book.title.presence || File.basename(book.relative_path, ".*"),
      "authors" => book.authors.map(&:name).join(", "),
      "series" => book.series&.name,
      "description" => Extractors.plain_text(book.description),
      "subjects" => book.tags.map(&:name).join(", ")
    }
  end
end
