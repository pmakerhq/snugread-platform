module Books
  # Fills word_count (and page_count for image-only EPUBs) from the book text. Assigns without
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
      return book if chunks.zero?

      words = unspaced ? units / 2 : units
      if words < IMAGE_ONLY_WORDS
        # Image-only EPUB: spine size as pages (comic rate). Scanned PDF: PDF rate on page_count.
        book.page_count ||= chunks if book.format_epub?
        book.word_count = nil
      else
        book.word_count = words
      end
      book
    end
  end
end
