module Api
  module V1
    # The notes other readers shared on a book, as far as the user of the token has read (SharedNotes). The whole list
    # each time, and no count of what is missing: a client replaces what it had, so a withdrawn note disappears.
    class SharedNotesController < BaseController
      def index
        no_store
        @notes = SharedNotes.new(book: Book.browsable.find(params[:book_id]), user: Current.user).to_a
      end
    end
  end
end
