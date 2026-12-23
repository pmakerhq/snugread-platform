module Api
  module V1
    # The admin's own cover; reading it is Api::V1::BooksController#cover.
    class BookCoversController < BaseController
      before_action :require_admin
      before_action :set_book

      # The cover of the book file again, read in the background.
      def create
        @book.reset_cover
        render "api/v1/books/show", status: :accepted
      end

      # Nothing is saved unless the image passes Book's cover validations.
      def update
        upload = params[:cover]
        return unprocessable(I18n.t("books.covers.update.missing")) unless upload.is_a?(ActionDispatch::Http::UploadedFile)

        @book.replace_cover(upload)
        @book.save!(context: :user_edit)
        render "api/v1/books/show"
      end

      def destroy
        @book.remove_cover
        head :no_content
      end

      private
        def set_book
          @book = Book.find(params[:book_id])
        end
    end
  end
end
