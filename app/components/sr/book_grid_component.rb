module Sr
  # Responsive grid of book cards: 2 columns on phones up to 6 on wide screens.
  # footer: optional lambda called with each book; its markup goes under the card (e.g. a remove button).
  # selectable: adds a selection checkbox to each card (inside an Sr::BookSelectionComponent).
  class BookGridComponent < ApplicationComponent
    def initialize(books:, show_library: false, footer: nil, selectable: false)
      @books = books
      @show_library = show_library
      @footer = footer
      @selectable = selectable
      @read_statuses = ReadStatus.for_books(Current.user, books)
      @percentages = Current.user ? Current.user.reading_progresses.where(book_id: books.map(&:id)).pluck(:book_id, :percentage).to_h : {}
    end

    def call
      tag.div(safe_join(@books.map { |book| item(book) }), class: "sr-grid")
    end

    private
      def item(book)
        card = render(Sr::BookCardComponent.new(book:, show_library: @show_library, read_status: @read_statuses[book.id], percentage: @percentages[book.id]))
        return card unless @footer || @selectable

        parts = [ (render(Sr::BookSelectCheckboxComponent.new(book:)) if @selectable), card, (@footer&.call(book)) ].compact
        tag.div(safe_join(parts), id: helpers.dom_id(book, :grid_item), class: class_names("flex min-w-0 flex-col gap-1", "sr-book-select": @selectable),
                                   data: ({ bulk_selection_target: "item" } if @selectable))
      end
  end
end
