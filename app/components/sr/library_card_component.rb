module Sr
  # A library on the libraries index: a shelf of up to five covers standing on a plank, the name (the
  # card's one link, stretched over the whole card), its kind and access, counts, and what is going on
  # (import running; for admins, books to review and problem files, as their own links).
  class LibraryCardComponent < ApplicationComponent
    SIZES = "(min-width: 768px) 80px, 20vw".freeze

    def initialize(library:, stats: Library::Stats.empty, books: [], admin: false)
      @library = library
      @stats = stats
      @books = books.first(Library::SHELF_SIZE)
      @admin = admin
    end

    private
      attr_reader :library, :stats, :books

      def admin? = @admin

      # Admins: books to review and problem files, on their own row under what the library is.
      def attention? = admin? && (stats.to_review + stats.problems).positive?

      def cover(book) = render(Sr::CoverComponent.new(book: book, variants: %i[ thumb ], sizes: SIZES, initial: true))

      # Dashed outlines for the free places; an empty shelf shows the library initial in the first one.
      def slots
        Array.new(Library::SHELF_SIZE - books.size) do |index|
          initial = library.name.first.upcase if books.empty? && index.zero?
          tag.span(initial, class: "sr-libcard__slot", "aria-hidden": true)
        end
      end

      def counts
        return t("sr.library_card_component.empty") if stats.books.zero?

        [ t("browse.book_count", count: stats.books),
          (t("sr.library_card_component.series", count: stats.series) if stats.series.positive?),
          (t("sr.library_card_component.authors", count: stats.authors) if stats.authors.positive?) ].compact
      end

      def details
        return [] if stats.books.zero?

        [ helpers.number_to_human_size(stats.bytes),
          (t("sr.library_card_component.last_added", time: helpers.time_ago_in_words(stats.last_added_at)) if stats.last_added_at) ].compact
      end

      def separated(parts) = safe_join(Array(parts), safe_join([ " ", tag.span("·", "aria-hidden": true), " " ]))
  end
end
