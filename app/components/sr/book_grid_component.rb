module Sr
  # Responsive grid of book cards: 2 columns on phones up to 6 on wide screens.
  # footer: optional lambda called with each book; its markup goes under the card (e.g. a remove button).
  class BookGridComponent < ApplicationComponent
    def initialize(books:, show_library: false, footer: nil)
      @books = books
      @show_library = show_library
      @footer = footer
    end

    def call
      tag.div(safe_join(@books.map { |book| item(book) }), class: "sr-grid")
    end

    private
      def item(book)
        card = render(Sr::BookCardComponent.new(book:, show_library: @show_library))
        return card unless @footer

        tag.div(safe_join([ card, @footer.call(book) ]), id: helpers.dom_id(book, :grid_item), class: "flex min-w-0 flex-col gap-1")
      end
  end
end
