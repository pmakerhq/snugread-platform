module Api
  module V1
    # The audiobook read along with a book. Admins attach and detach it.
    class AudiobooksController < BaseController
      include AudiobookReading

      before_action :require_admin, except: :show
      before_action :set_book, only: :update
      before_action :set_audiobook, only: %i[ show destroy ]

      def show
        audiobook_changed?
      end

      def update
        return unprocessable I18n.t("audiobooks.errors.no_text") unless @book.reflowable?

        @audiobook = Audiobook.attachable.or(Audiobook.where(book: @book)).find(params.expect(:audiobook_id))
        @audiobook.attach!(@book) unless @audiobook.book_id == @book.id
        render :show
      end

      def destroy
        @audiobook.detach!
        head :no_content
      end
    end
  end
end
