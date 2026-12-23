module Enrichment
  # Completes the blank metadata of one book from Open Library, then Google Books, then the BnF. The book is
  # always re-read first. A book without ISBN is first identified offline from its own pages (Identification),
  # then, when the lookups still give no ISBN, by its cover (CoverMatch): a found ISBN is recorded with its
  # evidence as source and drives an exact lookup. A rate-limited or failing provider never holds the others back: what the rest
  # found is applied, and Unavailable is raised only when no provider could be asked. Values are written through Book#assign_metadata with the provider as
  # source, so user-locked and file-read fields are never replaced. Returns how many fields changed.
  class Run
    FIELDS = %i[ title authors publisher published_on description language isbn cover ].freeze
    PROVIDERS = { "open_library" => OpenLibrary, "google_books" => GoogleBooks, "bnf" => Bnf }.freeze

    # The model gave no usable answer (refusal, malformed reply, nothing recognized).
    class NoAnswer < StandardError; end

    def self.call(book) = new(book).call

    # The bulk "Identify" action: asks the AI whatever the book's metadata, keeps the answer in the review
    # queue and changes nothing else. Raises NoAnswer, Unavailable or the backend error.
    def self.suggest(book) = new(book).suggest

    def suggest
      raise Unavailable, nil unless Setting.ai_identification?

      @book.analyzing = true
      identify_with_ai(suggest_only: true)
    ensure
      @book.analyzing = false
    end

    def initialize(book)
      @book = book.reload
    end

    def call
      before = snapshot
      @book.analyzing = true
      identify
      results = lookups
      if @book.isbn.blank? && results.values.none?(&:isbn) && (isbn = cover_match)
        record(isbn, "cover_match")
        results = lookups
      end
      # Nobody could be asked: the job tries again once a provider has cooled down.
      raise Unavailable, @retry_at if @retry_at && !@asked
      apply(results)
      identify_with_ai if identify_with_ai?
      before.zip(snapshot).count { _1 != _2 }
    ensure
      @book.analyzing = false
    end

    private
      # The ISBN printed in, or scanned from, the file. Kept a day per file version: a lookup retried after
      # a cooldown does not scan the pages again.
      def identify
        return if @book.isbn.present? || @book.locked_fields.include?("isbn")

        found = Rails.cache.fetch([ "identification", @book.id, @book.checksum ], expires_in: 1.day) { Identification.call(@book)&.to_h }
        return unless found

        @hint = found[:position]
        record(found[:isbn], found[:evidence]) if found[:isbn]
      end

      def record(isbn, evidence)
        @book.assign_metadata(Extractors::Result.new(isbn:), source: evidence)
      end

      # Only the book's own cover (read from the file) can identify it.
      def cover_match
        return unless @book.cover.attached? && %w[ file user ].include?(@book.metadata_sources["cover"])
        return if @book.locked_fields.include?("isbn") || Enrichment.cooling_until(CoverMatch::SOURCE)

        # Tool names and placeholders left by an older import never reach the query.
        title = @book.title unless Extractors.junk_title?(@book.title, filename: @book.relative_path)
        query = [ @book.series&.name, title, author_name, (@hint if @book.series_position.nil?) ].compact.uniq.join(" ")
        CoverMatch.call(@book.cover.download, query:, language: @book.language) if query.present?
      rescue RateLimited, TemporaryError => e
        Rails.logger.info("Enrichment: cover match cooling down: #{e.message}")
        @retry_at = [ @retry_at, Enrichment.cool_down(CoverMatch::SOURCE, e) ].compact.min
        nil
      end

      # First author that is a person: tool names left by an older import are never searched.
      def author_name = @book.authors.map(&:name).find { !Extractors.junk_author?(_1, filename: @book.relative_path) }

      def apply(results)
        merge(results).each { |source, fields| @book.assign_metadata(Extractors::Result.new(**fields), source:) if fields.any? }
      end

      # { "open_library" => Result, ... } for the providers that found the book. A comic without author
      # is looked up by series and title (the BnF only).
      def lookups(isbn: Extractors::Isbn.normalize(@book.isbn), title: @book.title, author: author_name,
                  series: (@book.series&.name if @book.comic_like?))
        clients = PROVIDERS.transform_values(&:new)
        return {} unless isbn || (title.present? && (author || series))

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
            result = isbn ? client.lookup(isbn:, cover:) : client.search(title:, author:, series:, cover:)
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

      def identify_with_ai?
        return false unless Setting.ai_identification? && @book.identified_at.nil?

        sources = @book.metadata_sources
        @book.authors.reload
        author_name.nil? || sources["authors"] == "path" || sources["title"].in?([ nil, "path" ]) ||
          (@book.comic_like? && @book.series.nil?)
      end

      # Never fails the enrichment: a refusal, a bad answer or an error leaves the book as it is. An answer
      # no catalogue confirms waits in the review queue (Book#ai_suggestion), even when applied as "ai",
      # unless it changes nothing.
      # With suggest_only (the bulk "Identify" action) nothing is applied, confirmed answers go to the queue too,
      # and failures are raised for the bulk summary.
      def identify_with_ai(suggest_only: false)
        backend = AiIdentification.backend::SOURCE
        if (until_time = Enrichment.cooling_until(backend))
          raise Unavailable, until_time if suggest_only

          return
        end

        answer = AiIdentification.call(@book)
        @book.update_columns(identified_at: Time.current)
        raise NoAnswer if suggest_only && answer.nil?
        return unless answer

        confirmed = lookups(isbn: answer.isbn, title: answer.title, author: answer.authors.first,
                            series: (answer.series if @book.comic_like?)).select { |_, result| same_title?(result, answer) }
        if suggest_only || confirmed.empty?
          queue_review(suggestion(answer, confirmed))
          return if suggest_only
        end
        apply(confirmed)
        # A confirmed identity vouches for the rest of the answer (series, number...), still below the providers.
        @book.assign_metadata(answer.to_result, source: "ai") if confirmed.any? || answer.high?
      rescue RateLimited, TemporaryError => e
        Rails.logger.info("AI identification: #{backend} cooling down: #{e.message}")
        Enrichment.cool_down(backend, e)
        raise if suggest_only
      rescue NoAnswer, Unavailable
        raise
      rescue StandardError => e
        Rails.logger.error("AI identification failed for book #{@book.id}: #{e.class}: #{e.message}")
        raise if suggest_only
      end

      # Compared before anything is applied. An answer that changes nothing also drops an older suggestion.
      def queue_review(suggestion)
        if Books::Review.useful?(@book, suggestion)
          @book.update_columns(ai_suggestion: suggestion, verified_at: nil)
        elsif @book.ai_suggestion.present?
          @book.update_columns(ai_suggestion: nil)
          BookVerificationJob.perform_later(@book)
        end
      end

      # What the review queue shows: the answer, with the spelling of the catalogue that confirmed it.
      def suggestion(answer, confirmed)
        source, result = confirmed.first
        authors = result&.authors&.map { _1[:name] }.presence || answer.authors.map { SortName.display_person(_1) }
        { "title" => result&.title.presence || answer.title, "authors" => authors, "series" => answer.series,
          "series_position" => answer.series_position&.to_s("F")&.delete_suffix(".0"), "language" => answer.language,
          "isbn" => result&.isbn.presence || answer.isbn, "publisher" => result&.publisher.presence || answer.publisher,
          "confidence" => answer.confidence, "confirmed_by" => source }.compact_blank
      end

      # An ISBN read on a page can be wrong: the record it finds must carry the title the model read.
      def same_title?(result, answer)
        Enrichment.normalize(result.title).present? && Enrichment.normalize(result.title) == Enrichment.normalize(answer.title)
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
