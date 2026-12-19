module Reader
  # Drawer shell for the bookmarks panel, holding the list of the current book.
  class BookmarksDrawerComponent < ApplicationComponent
    def initialize(book:, bookmarks:)
      @book = book
      @bookmarks = bookmarks
    end
  end
end
