module Annotations
  # The user's highlights of a book in reading order, with the Markdown export. Rendered inside the
  # reader panel (a Turbo Frame, `panel: true`) and on the book page.
  class ListComponent < ApplicationComponent
    def initialize(book:, annotations:, panel: false)
      @book = book
      @annotations = annotations
      @panel = panel
    end

    private
      attr_reader :book, :annotations

      def panel? = @panel
  end
end
