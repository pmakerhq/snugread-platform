module Api
  module V1
    class ShelvesController < BaseController
      include BookListing

      def index
        I18n.with_locale(Current.user.locale.presence || I18n.default_locale) do
          @shelves = SmartShelf.all
          render :index
        end
      end

      def books
        render_books SmartShelf.find!(params[:id]).relation
      end
    end
  end
end
