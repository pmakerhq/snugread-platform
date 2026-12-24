module Annotations
  # One highlight away from its book, as it looks on the page: whole, in the reading typeface, under its color. With
  # the note, the color in words, the chapter and a link to the place. See docs/design-system/components/Passage.md.
  class PassageComponent < ItemComponent
    # marked: [ text, note ] with the words looked for between the sentinels of BookSearchEntry.
    # openable: false when the book is not there any more.
    def initialize(annotation:, marked: nil, openable: true)
      super(annotation:)
      @text, @note = marked || [ annotation.text, annotation.note ]
      @openable = openable
    end

    private
      # The book's source wraps its lines anywhere: only an empty line is a new paragraph.
      def text = safe_join(@text.split(/\R\s*\R/).map { BookSearchEntry.highlight(it) }, tag.br + tag.br)
      def note = BookSearchEntry.highlight(@note)
      def openable? = @openable
  end
end
