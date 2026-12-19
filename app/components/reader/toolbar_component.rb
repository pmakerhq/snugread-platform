module Reader
  # Top bar of a reader page: back to the book, title with the current chapter, TOC toggle.
  # The block fills the slot for the settings, bookmarks and annotations buttons.
  class ToolbarComponent < ApplicationComponent
    def initialize(book:)
      @book = book
    end

    def title = @book.title.presence || File.basename(@book.relative_path, ".*")
  end
end
