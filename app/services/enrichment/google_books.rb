module Enrichment
  # https://developers.google.com/books/docs/v1/using
  class GoogleBooks
    ENDPOINT = "https://www.googleapis.com/books/v1/volumes".freeze
    SOURCE = "google_books".freeze
    IMAGE_SIZES = %w[ extraLarge large medium small thumbnail smallThumbnail ].freeze

    # Extractors::Result of the first volume carrying the ISBN, or nil.
    def lookup(isbn:, cover: true)
      isbn13 = Extractors::Isbn.normalize(isbn) or return
      volume = items(%(isbn:#{isbn13})).find { identifiers(_1).include?(isbn13) } or return
      from_volume(volume, cover:)
    end

    # Result of the first volume whose title and one author match exactly, or nil (always without author).
    def search(title:, author:, series: nil, cover: true)
      return unless author

      volume = items(%(intitle:"#{title}" inauthor:"#{author}")).find do
        info = _1["volumeInfo"].to_h
        Matcher.match?(title:, author:, found_title: info["title"], found_authors: info["authors"])
      end
      from_volume(volume, isbn: true, cover:) if volume
    end

    private
      def items(query)
        params = { q: query }
        key = ENV["GOOGLE_BOOKS_API_KEY"].presence
        params[:key] = key if key
        Http.json("#{ENDPOINT}?#{URI.encode_www_form(params)}", provider: SOURCE)&.dig("items") || []
      end

      def identifiers(volume)
        Array(volume.dig("volumeInfo", "industryIdentifiers")).filter_map { Extractors::Isbn.normalize(_1["identifier"]) }
      end

      def from_volume(volume, cover:, isbn: false)
        info = volume["volumeInfo"].to_h
        Extractors::Result.new(
          title: Extractors.clean(info["title"]),
          authors: Array(info["authors"]).filter_map { (name = Extractors.clean(_1)) && { name:, sort_name: nil, role: "author" } },
          publisher: Extractors.clean(info["publisher"]),
          published_on: Enrichment.published_on(info["publishedDate"]),
          language: Extractors.language(info["language"]),
          description: Extractors.plain_text(info["description"]),
          isbn: (identifiers(volume).first if isbn),
          cover: (Cover.fetch(image_url(info["imageLinks"]), provider: SOURCE) if cover)
        )
      end

      # Largest available image, upgraded to https.
      def image_url(links)
        url = IMAGE_SIZES.filter_map { links&.dig(_1) }.first
        url&.sub(/\Ahttp:/, "https:")
      end
  end
end
