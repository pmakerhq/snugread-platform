module Api
  module V1
    class ComicSettingsController < BaseController
      before_action :set_book

      def show
      end

      # Generated clients send null for the fields they leave out, so null means unchanged.
      def update
        ComicSetting.save_for!(user: Current.user, book: @book, **params.permit(:direction, :layout, standalone_pages: []).to_h.symbolize_keys)
        render :show
      end

      private
        def set_book
          @book = Book.browsable.comics.find(params[:book_id])
        end
    end
  end
end
