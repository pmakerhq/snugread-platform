module Sr
  # A book as its cover with title and first author underneath. One link, named by its title text.
  class BookCardComponent < ApplicationComponent
    # percentage: the current user's reading progress (0.0-1.0); fills the cover bar while reading.
    def initialize(book:, show_library: false, read_status: nil, percentage: nil)
      @book = book
      @show_library = show_library
      @read_status = read_status
      @percentage = percentage
    end

    def reading_bar? = @read_status&.reading? && @percentage&.positive?

    def title = @book.title.presence || File.basename(@book.relative_path, ".*")

    def author = @book.authors.first&.name

    def author_line
      [ author, (@book.library.name if @show_library) ].compact.join(" · ")
    end
  end
end
