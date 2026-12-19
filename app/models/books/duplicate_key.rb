module Books
  # Normalized "title|first author|series position" used to spot the same work in two files.
  # Titles shorter than MIN_TITLE_LENGTH give no key: "1" or "A" would collide across the library.
  module DuplicateKey
    MIN_TITLE_LENGTH = 3

    def self.call(title:, author: nil, series_position: nil)
      normalized = I18n.transliterate(title.to_s).downcase.gsub(/[^a-z0-9\s]/, "").squish
      return if normalized.length < MIN_TITLE_LENGTH

      [ normalized, author.to_s, series_position&.to_f.to_s.delete_suffix(".0") ].join("|")
    end

    def self.for(book) = call(title: book.title, author: book.book_authors.first&.author&.normalized_name, series_position: book.series_position)
  end
end
