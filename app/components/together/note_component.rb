module Together
  # A note another reader shared (SharedNotes::Note): who, what they wrote, then the passage it is about.
  class NoteComponent < ApplicationComponent
    # panel: in the reader, where the link turns the page instead of loading it again.
    def initialize(note:, book:, panel: false)
      @note = note
      @book = book
      @panel = panel
    end

    private
      attr_reader :note, :book

      def href = helpers.book_reader_path(book, shared_note: note.id)

      def link_data
        { turbo: false }.merge(@panel ? { action: "reader-together#jump", reader_together_locator_param: note.locator.to_json } : {})
      end
  end
end
