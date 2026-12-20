module Books
  # Length of a book: reading time derived from a word count or a page count, and the
  # page count shown to readers (real for PDF and comics, estimated for reflowable formats).
  module ReadingTime
    WORDS_PER_MINUTE = 250
    COMIC_SECONDS_PER_PAGE = 15
    # Text PDFs only: a scanned comic saved as PDF (image_only) reads at the comic rate.
    PDF_MINUTES_PER_PAGE = 2
    # Characters per minute for languages written without spaces; word_count then stores chars / 2.
    CHARACTERS_PER_MINUTE = 500
    UNSPACED_LANGUAGES = %w[ zh ja th ].freeze
    FIXED_LAYOUT_FORMATS = %w[ pdf cbz cbr ].freeze

    module_function

    def minutes_for(book)
      if book.word_count
        (book.word_count / WORDS_PER_MINUTE.to_f).ceil
      elsif book.format_pdf? && !book.image_only? && book.page_count
        book.page_count * PDF_MINUTES_PER_PAGE
      elsif book.page_count
        (book.page_count * COMIC_SECONDS_PER_PAGE / 60.0).ceil
      end
    end

    # [count, estimated], or nil when the length is unknown.
    def pages_for(book)
      if book.format.in?(FIXED_LAYOUT_FORMATS) && book.page_count
        [ book.page_count, false ]
      elsif book.word_count
        [ [ book.word_count / WORDS_PER_MINUTE, 1 ].max, true ]
      elsif book.page_count
        [ book.page_count, false ]
      end
    end
  end
end
