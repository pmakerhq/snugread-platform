module Api
  module V1
    # The library map (LibraryMap). 404 when the server has none, as on the web.
    class MapsController < BaseController
      include BookListing

      before_action { raise ActiveRecord::RecordNotFound unless LibraryMap.available? }

      def show
        @places = LibraryMap.places(Current.user)
      end

      def books
        render_books MapArea.find(params[:id]).typical
      end
    end
  end
end
