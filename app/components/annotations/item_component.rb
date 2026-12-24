module Annotations
  # One highlight: chapter, excerpt, note and color (as a word, never color alone), linking to its place.
  # In the reader panel the link is intercepted to turn the page; the delete button only exists there.
  class ItemComponent < ApplicationComponent
    def initialize(annotation:, panel: false)
      @annotation = annotation
      @panel = panel
    end

    private
      attr_reader :annotation

      def panel? = @panel
      def sharing? = annotation.note.present? && ReadingTogether.available?

      def book = annotation.book

      def href = book_reader_path(book, highlight: annotation.id)
  end
end
