module Books
  # A book is verified when SnugRead can vouch for it end to end: its title and authors were confirmed
  # (a catalogue, the ISBN read in the file, or an admin), no AI suggestion waits in the review queue,
  # every confirmed value is written into the file, and the file sits at its BookLayout path.
  # A read-only library, or a format SnugRead never writes, is never verified: the file can't be vouched for.
  module Verification
    module_function

    # Called once the work on a book settles: after enrichment, write-back, organizing and reviews.
    def refresh(book)
      book.reload
      verified = verified?(book)
      book.update_columns(verified_at: verified ? (book.verified_at || Time.current) : nil) if verified != book.verified?
    end

    def verified?(book)
      return false if book.ai_suggestion.present? || !book.ready? || book.removed_at
      return false unless %w[ title authors ].all? { Book::CONFIRMED_SOURCES.include?(book.metadata_sources[_1]) }
      return false unless book.library.writable? && (writer = MetadataWriteBackJob.writer(book)) && File.file?(book.absolute_path)

      confirmed = book.metadata_sources.select { |_, source| Book::CONFIRMED_SOURCES.include?(source) }.keys
      return false if (writer.pending(book.absolute_path, book, fields: confirmed & writer::FIELDS) - %w[ cover ]).any?

      BookLayout.at?(book.relative_path, BookLayout.relative_path(**book.layout_attributes))
    rescue StandardError => e
      Rails.logger.warn("Books::Verification: book #{book.id} not checked: #{e.class}: #{e.message.truncate(200)}")
      false
    end
  end
end
