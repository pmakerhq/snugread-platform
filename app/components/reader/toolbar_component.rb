module Reader
  # Top bar of a reader page: back to the book, title with the current chapter, TOC toggle.
  # The block fills the slot for the bookmark, settings and Tools buttons: with these, a 390px screen is full.
  # Anything else goes into Tools (docs/design-system/components/ReaderTools.md).
  class ToolbarComponent < ApplicationComponent
    def initialize(book:)
      @book = book
    end

    def title = @book.title.presence || File.basename(@book.relative_path, ".*")
  end
end
