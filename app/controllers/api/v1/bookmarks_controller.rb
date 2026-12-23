module Api
  module V1
    class BookmarksController < BaseController
      include IncrementalSync
      include ClientTimes

      self.default_rate_limit = false
      api_rate_limit to: 600, name: "read", only: :index
      api_rate_limit to: 120, name: "write", except: :index

      before_action :set_bookmark, only: %i[ update destroy ]

      def index
        @bookmarks = sync_page(Bookmark)
      end

      def create
        book = Book.browsable.find(params.expect(:book_id))
        @bookmark = Bookmark.place!(user: Current.user, book: book, locator: locator_param, created_at: client_time(params[:created_at], book), **params.permit(:uuid, :label).to_h.symbolize_keys)
        render :show, status: @bookmark.previously_new_record? ? :created : :ok
      end

      # Generated clients send null for the fields they leave out, so null means unchanged.
      def update
        @bookmark.update!(params.permit(:label).compact)
        render :show
      end

      def destroy
        @bookmark.destroy!
        head :no_content
      end

      private
        def set_bookmark
          @bookmark = Current.user.bookmarks.where(book: Book.browsable).find(params[:id])
        end
    end
  end
end
