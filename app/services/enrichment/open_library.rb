module Enrichment
  # https://openlibrary.org/developers/api
  class OpenLibrary
    HOST = "https://openlibrary.org".freeze
    COVERS = "https://covers.openlibrary.org".freeze
    SOURCE = "open_library".freeze

    # Extractors::Result for an ISBN (any spelling), or nil. Tries the ISBN-13, then the ISBN-10.
    def lookup(isbn:, cover: true)
      isbn13 = Extractors::Isbn.normalize(isbn) or return
      [ isbn13, isbn10(isbn13) ].compact.each do |candidate|
        data = edition(candidate)
        return from_edition(data, candidate, cover) if data
      end
      nil
    end

    # Result for the first of 5 candidates whose title and one author match exactly, or nil (always without author).
    def search(title:, author:, series: nil, cover: true)
      return unless author

      query = URI.encode_www_form(title:, author:, limit: 5, fields: "key,title,author_name,isbn,first_publish_year,language,cover_i")
      docs = Http.json("#{HOST}/search.json?#{query}", provider: SOURCE)&.dig("docs") || []
      doc = docs.find { Matcher.match?(title:, author:, found_title: _1["title"], found_authors: _1["author_name"]) } or return
      Extractors::Result.new(
        title: Extractors.clean(doc["title"]),
        authors: Array(doc["author_name"]).filter_map { author_entry(_1) },
        published_on: Enrichment.published_on(doc["first_publish_year"]),
        language: Enrichment.language(Array(doc["language"]).first),
        isbn: Array(doc["isbn"]).filter_map { Extractors::Isbn.normalize(_1) }.first,
        cover: (fetch_cover("#{COVERS}/b/id/#{doc["cover_i"]}-L.jpg?default=false") if cover && doc["cover_i"])
      )
    end

    private
      def edition(isbn)
        Http.json("#{HOST}/api/books?bibkeys=ISBN:#{isbn}&format=json&jscmd=data", provider: SOURCE)&.dig("ISBN:#{isbn}").presence
      end

      def from_edition(data, isbn, cover)
        Extractors::Result.new(
          title: Extractors.clean(data["title"]),
          authors: Array(data["authors"]).filter_map { author_entry(_1["name"]) },
          publisher: Extractors.clean(Array(data["publishers"]).first&.dig("name")),
          published_on: Enrichment.published_on(data["publish_date"]),
          description: description(data),
          cover: (fetch_cover("#{COVERS}/b/isbn/#{isbn}-L.jpg?default=false") if cover)
        )
      end

      # The description lives on the linked work; a string or { "type": "/type/text", "value": ... }.
      def description(data)
        key = data.dig("works", 0, "key") or return
        value = Http.json("#{HOST}#{key}.json", provider: SOURCE)&.dig("description")
        Extractors.plain_text(value.is_a?(Hash) ? value["value"] : value)
      end

      def author_entry(name)
        name = Extractors.clean(name)
        { name:, sort_name: nil, role: "author" } if name
      end

      def fetch_cover(url) = Cover.fetch(url, provider: SOURCE)

      def isbn10(isbn13)
        return unless isbn13.start_with?("978")

        body = isbn13[3, 9]
        check = (11 - (body.chars.each_with_index.sum { |c, i| c.to_i * (10 - i) } % 11)) % 11
        body + (check == 10 ? "X" : check.to_s)
      end
  end
end
