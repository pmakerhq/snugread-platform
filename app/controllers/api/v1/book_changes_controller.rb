module Api
  module V1
    # The history of a book's details (BookChange), as on its page.
    class BookChangesController < BaseController
      before_action :require_admin

      def index
        book = Book.where(removed_at: nil).find(params[:book_id])
        @changes = paginate(book.book_changes)
        @restorable = book.library.writable?
      end
    end
  end
end
