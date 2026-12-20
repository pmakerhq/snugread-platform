module Enrichment
  # Completes the blank metadata of one book from Open Library, then Google Books, then the BnF. The book is
  # always re-read first. Values are written through Book#assign_metadata with the provider as
  # source, so user-locked and file-read fields are never replaced. Returns how many fields changed.
  class Run
    FIELDS = %i[ title authors publisher published_on description language isbn cover ].freeze
    PROVIDERS = { "open_library" => OpenLibrary, "google_books" => GoogleBooks, "bnf" => Bnf }.freeze

    def self.call(book) = new(book).call

    def initialize(book)
      @book = book.reload
    end

    def call
      before = snapshot
      results = lookups
      raise @error if results.empty? && @error
      return 0 if results.empty?

      @book.analyzing = true
      merge(results).each { |source, fields| @book.assign_metadata(Extractors::Result.new(**fields), source:) if fields.any? }
      changed = before.zip(snapshot).count { _1 != _2 }
      # What one provider found is kept; the job retries the provider that was rate limited or down.
      raise @error if @error
      changed
    ensure
      @book.analyzing = false
    end

    private
      # { "open_library" => Result, ... } for the providers that found the book.
      def lookups
        clients = PROVIDERS.transform_values(&:new)
        isbn = Extractors::Isbn.normalize(@book.isbn)
        author = @book.authors.first&.name
        # A comic without author is looked up by series and title (the BnF only).
        series = @book.series&.name if @book.comic_like?
        return {} unless isbn || (@book.title.present? && (author || series))

        cover = cover_wanted?
        clients.each_with_object({}) do |(source, client), found|
          begin
            result = isbn ? client.lookup(isbn:, cover:) : client.search(title: @book.title, author:, series:, cover:)
          rescue RateLimited, TemporaryError => e
            @error ||= e
            next
          end
          found[source] = result if result
          cover &&= result&.cover.nil?
        end
      end

      # First provider wins each field, the next one fills what is still blank.
      def merge(results)
        taken = {}
        results.to_h do |source, result|
          fields = FIELDS.each_with_object({}) do |field, picked|
            value = result.public_send(field)
            next if value.blank? || taken.key?(field)

            taken[field] = true
            picked[field] = value
          end
          [ source, fields ]
        end
      end

      # Only a missing cover or one that itself came from enrichment is replaced.
      def cover_wanted?
        return false if @book.locked_fields.include?("cover")

        !@book.cover.attached? || PROVIDERS.key?(@book.metadata_sources["cover"])
      end

      def snapshot
        [ @book.title, @book.authors.reload.map(&:name), @book.publisher, @book.published_on, @book.description,
          @book.language, @book.isbn, @book.cover.attached? ? @book.cover.blob.checksum : nil ]
      end
  end
end
