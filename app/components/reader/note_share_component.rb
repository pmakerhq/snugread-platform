module Reader
  # Under the actions of the selection popover, on a highlight that has a note: share it, or stop.
  class NoteShareComponent < ApplicationComponent
    def initialize(book:)
      @book = book
    end
  end
end
