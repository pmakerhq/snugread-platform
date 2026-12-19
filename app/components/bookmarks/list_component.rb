module Bookmarks
  # The user's bookmarks of a book in reading order, in a Turbo Frame so that streams and the reader
  # panel can replace it. Used by the reader drawer and the book page.
  class ListComponent < ApplicationComponent
    def initialize(book:, bookmarks:)
      @book = book
      @bookmarks = bookmarks
    end
  end
end
