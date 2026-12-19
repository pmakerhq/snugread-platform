module Sr
  # Responsive grid of book cards: 2 columns on phones up to 6 on wide screens.
  class BookGridComponent < ApplicationComponent
    def initialize(books:, show_library: false)
      @books = books
      @show_library = show_library
    end

    def call
      tag.div(safe_join(@books.map { |book| render(Sr::BookCardComponent.new(book:, show_library: @show_library)) }), class: "sr-grid")
    end
  end
end
