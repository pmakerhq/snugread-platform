module Enrichment
  # Completes the blank metadata of one book from Open Library, then Google Books, then the BnF. The book is
  # always re-read first. A rate-limited or failing provider never holds the others back: what the rest
  # found is applied, and Unavailable is raised only when no provider could be asked. Values are written through Book#assign_metadata with the provider as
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
      # Nobody could be asked: the job tries again once a provider has cooled down.
      raise Unavailable, @retry_at if @retry_at && !@asked
      return 0 if results.empty?

      @book.analyzing = true
      merge(results).each { |source, fields| @book.assign_metadata(Extractors::Result.new(**fields), source:) if fields.any? }
      before.zip(snapshot).count { _1 != _2 }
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

        # Only the BnF searches without an author.
        clients = clients.slice("bnf") unless isbn || author

        cover = cover_wanted?
        clients.each_with_object({}) do |(source, client), found|
          # A provider cooling down is skipped without a request; one that fails now starts cooling down.
          if (deadline = Enrichment.cooling_until(source))
            @retry_at = [ @retry_at, deadline ].compact.min
            next
          end
          begin
            result = isbn ? client.lookup(isbn:, cover:) : client.search(title: @book.title, author:, series:, cover:)
          rescue RateLimited, TemporaryError => e
            Rails.logger.info("Enrichment: #{source} cooling down: #{e.message}")
            @retry_at = [ @retry_at, Enrichment.cool_down(source, e) ].compact.min
            next
          end
          @asked = true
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
