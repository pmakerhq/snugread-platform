module Sr
  # Segmented control on the book page: one button per status (aria-pressed marks the current one) and Clear.
  class ReadStatusControlComponent < ApplicationComponent
    def initialize(book:, read_status:)
      @book = book
      @status = read_status&.status
    end
  end
end
