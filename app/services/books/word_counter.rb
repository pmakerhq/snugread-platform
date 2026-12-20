module Books
  # Fills word_count (page_count for image-only EPUBs, image_only for PDFs) from the book text. Assigns without
  # saving; the caller persists. A language written without spaces counts characters, stored as
  # chars / 2 so the 250 words per minute rate matches 500 characters per minute.
  module WordCounter
    # Below this a book has no real text: an illustrated or fixed-layout EPUB, or a scanned PDF.
    IMAGE_ONLY_WORDS = 50

    module_function

    def call(book)
      unspaced = book.language.to_s.start_with?(*ReadingTime::UNSPACED_LANGUAGES)
      units = 0
      chunks = 0
      TextExtractor.each_chunk(book) do |text|
        chunks += 1
        units += unspaced ? text.scan(/[[:word:]]/).size : text.scan(/[[:word:]]+/).size
      end
      words = unspaced ? units / 2 : units
      # A scanned PDF has no text layer at all: no chunk.
      book.image_only = book.format_pdf? && words < IMAGE_ONLY_WORDS
      return book if chunks.zero?

      if words < IMAGE_ONLY_WORDS
        # Image-only EPUB: spine size as pages (comic rate). Scanned PDF: comic rate on page_count.
        book.page_count ||= chunks if book.format_epub?
        book.word_count = nil
      else
        book.word_count = words
      end
      book
    end
  end
end
