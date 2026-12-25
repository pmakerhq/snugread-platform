# Keeps the full-text index (book_search_entries) in sync with a book: metadata columns plus extracted
# body text. Idempotent: the row is replaced in one short transaction keyed by rowid. The body is only
# re-read from the file when the file changed since the last indexing; a metadata change reuses it.
# The same pass records where each section of the book starts (BookSection).
class SearchIndexJob < ApplicationJob
  queue_as :search
  # Lowest priority: Solid Queue runs smaller numbers first, so indexing never starves analysis.
  queue_with_priority 50

  # Body text kept per book (characters); the rest stays searchable by metadata only, and Books::ReadText does
  # not have it. Above the longest novels (about 3.5 million); only omnibus editions are cut.
  MAX_BODY_CHARS = 5_000_000

  # One waiting job per book is enough: it reads the book when it starts. A running one may have read it already.
  def self.request(book_id)
    ActiveRecord.after_all_transactions_commit { perform_later(book_id) unless waiting?(book_id) }
  end

  def self.waiting?(book_id)
    return false unless BackgroundJob.available?

    SolidQueue::Job.where(class_name: name, finished_at: nil, id: SolidQueue::ReadyExecution.select(:job_id))
                   .exists?([ "json_extract(arguments, '$.arguments[0]') = ?", book_id ])
  end
  private_class_method :waiting?

  # Reads again every book indexed before its sections were recorded.
  def self.fill_sections
    books = Book.browsable.where(format: %w[ epub pdf mobi azw3 ]).where.not(id: BookSection.select(:book_id))
    books.in_batches(of: 500) do |batch|
      ids = batch.ids
      Book.where(id: ids).update_all(search_indexed_at: nil)
      ActiveJob.perform_all_later(ids.map { new(_1) })
    end
  end

  # A destroyed or non browsable book loses its row; nothing else to do.
  def perform(book_id)
    book = Book.find_by(id: book_id)
    unless book&.browsable?
      BookSearchEntry.delete_for(book_id)
      BookSection.where(book_id:).delete_all
      BookMeaning.where(book_id:).delete_all
      book&.update_columns(search_indexed_at: nil)
      return
    end

    body, sections = extract(book) if body_stale?(book)
    metadata = metadata(book)
    changed = sections && BookSearchEntry.where(rowid: book.id).pick(:body) != body
    described = BookSearchEntry.where(rowid: book.id).pick(*BookSearchEntry::METADATA) == metadata.values_at(*BookSearchEntry::METADATA)
    BookSearchEntry.transaction do
      forget_answers(book) if changed
      BookMeaning.where(book:).delete_all if changed || !described
      BookSearchEntry.replace(book.id, metadata, body:)
      BookSection.replace(book.id, sections) if sections
    end
    book.update_columns(search_indexed_at: Time.current)
    AudiobookAnalysisJob.perform_later(book.audiobook) if sections && book.audiobook
    MeaningIndexJob.wake
  end

  private

  def body_stale?(book)
    book.search_indexed_at.nil? || book.search_indexed_at <= book.file_mtime || !BookSearchEntry.indexed?(book.id)
  end

  # What the reading assistant wrote is about the text it read, and so are the places of the audiobook.
  def forget_answers(book)
    book.audiobook&.forget_text
    Recap.where(book:).delete_all
    AssistantRequest.where(book:).delete_all
  end

  # The body and its sections (none for a book without any text).
  def extract(book)
    body = +""
    offset = 0
    sections = Books::TextExtractor.each_section(book).with_index.map do |section, position|
      text = section.text.to_s.first(MAX_BODY_CHARS - offset)
      row = { position:, href: section.href, title: section.title, size: section.size, text_offset: offset, characters: text.length }
      if text.present?
        text = "#{text}\n".first(MAX_BODY_CHARS - offset)
        body << text
        offset += text.length
      end
      row
    end
    [ body, body.empty? ? [] : sections ]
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
