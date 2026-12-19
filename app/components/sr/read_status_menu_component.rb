module Sr
  # Quick status menu over the bottom right corner of a book cover. A popover, so it works without JS.
  # It sits beside the card link, never inside it.
  class ReadStatusMenuComponent < ApplicationComponent
    def initialize(book:, read_status:)
      @book = book
      @status = read_status&.status
    end

    def title = @book.title.presence || File.basename(@book.relative_path, ".*")
  end
end
