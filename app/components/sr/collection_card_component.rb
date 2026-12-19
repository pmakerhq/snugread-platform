module Sr
  # A collection as a 2x2 mosaic of its first covers, with its name and book count underneath.
  class CollectionCardComponent < ApplicationComponent
    SIZES = "(min-width: 640px) 100px, 22vw".freeze

    def initialize(collection:, books:, count:)
      @collection = collection
      @count = count
      @books = books.first(4)
    end

    def call
      tag.a(safe_join([ mosaic, name, count ]), href: helpers.collection_path(@collection), class: "sr-book", id: helpers.dom_id(@collection))
    end

    private
      def mosaic
        cells = Array.new(4) { |index| (cover(@books[index]) if @books[index]) || tag.span(class: "sr-mosaic__empty") }
        tag.span(safe_join(cells), class: "sr-mosaic")
      end

      def cover(book) = render(Sr::CoverComponent.new(book: book, variants: %i[ thumb ], sizes: SIZES))

      def name = tag.span(@collection.name, class: "sr-book__title", title: @collection.name)

      def count = tag.span(t("browse.book_count", count: @count), class: "sr-book__author")
  end
end
