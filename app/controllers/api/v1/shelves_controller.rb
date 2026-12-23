module Api
  module V1
    class ShelvesController < BaseController
      include BookListing

      def index
        @shelves = SmartShelf.all
      end

      def books
        render_books SmartShelf.find!(params[:id]).relation
      end
    end
  end
end
