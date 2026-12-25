module Api
  module V1
    # The "Verified" pill of the book page, or "Needs review": Books::Verification decides, never a client. Not a field of the
    # book: it changes without its updated_at, so a client that syncs books would keep an old value.
    class BookVerificationsController < BaseController
      before_action :require_admin

      def show
        @book = Book.where(removed_at: nil).find(params[:book_id])
      end
    end
  end
end
