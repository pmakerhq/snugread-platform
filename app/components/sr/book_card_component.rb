module Sr
  # A book as its cover with title and first author underneath. One link, named by its title text.
  class BookCardComponent < ApplicationComponent
    def initialize(book:, show_library: false)
      @book = book
      @show_library = show_library
    end

    def title = @book.title.presence || File.basename(@book.relative_path, ".*")

    def author = @book.authors.first&.name

    def author_line
      [ author, (@book.library.name if @show_library) ].compact.join(" · ")
    end
  end
end
