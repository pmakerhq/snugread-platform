module Enrichment
  # Identifies a book without ISBN by its cover: searches Google Books (editions, each with its own cover)
  # and keeps the edition whose cover thumbnail looks like ours (Books::Dhash). A cover this close makes a
  # loose title search trustworthy; anything farther, or two editions tied, gives nil. Returns an ISBN-13.
  class CoverMatch
    SOURCE = GoogleBooks::SOURCE
    MAX_DISTANCE = 10
    CANDIDATES = 6

    def self.call(cover, query:, language: nil) = new.call(cover, query:, language:)

    # cover: image bytes of the book's own cover.
    def call(cover, query:, language: nil)
      ours = Books::Dhash.call(cover).hash
      scored = candidates(query, language).filter_map do |isbn, url|
        bytes = Http.binary(url, provider: SOURCE, max_bytes: Cover::MAX_BYTES) or next
        [ Books::Dhash.distance(ours, Books::Dhash.call(bytes).hash), isbn ]
      rescue Vips::Error, BlockedHost
        nil
      end
      best, second = scored.sort_by(&:first)
      return unless best && best.first <= MAX_DISTANCE
      return if second && second.first == best.first && second.last != best.last

      best.last
    rescue Vips::Error
      nil
    end

    private
      # [isbn13, thumbnail url] of the first editions that have both.
      def candidates(query, language)
        params = { q: query, maxResults: 20, printType: "books" }
        params[:langRestrict] = language if language.present?
        params[:key] = ENV["GOOGLE_BOOKS_API_KEY"] if ENV["GOOGLE_BOOKS_API_KEY"].present?
        items = Http.json("#{GoogleBooks::ENDPOINT}?#{URI.encode_www_form(params)}", provider: SOURCE)&.dig("items") || []
        items.filter_map do |item|
          info = item["volumeInfo"].to_h
          isbn = Array(info["industryIdentifiers"]).filter_map { Extractors::Isbn.normalize(_1["identifier"]) }.first
          url = info.dig("imageLinks", "thumbnail")&.sub(/\Ahttp:/, "https:")
          [ isbn, url ] if isbn && url
        end.uniq(&:first).first(CANDIDATES)
      end
  end
end
