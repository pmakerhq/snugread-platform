module Api
  module V1
    # The highlights that come back today (HighlightReturn), and what the reader answers. `id` is that of the highlight.
    class ReturningHighlightsController < BaseController
      include ReaderTimeZone

      before_action :set_return, except: :index

      def index
        @highlights = HighlightReturn.today(Current.user).map(&:annotation)
      end

      def keep
        @return.keep!
        render :show
      end

      def dismiss
        @return.dismiss!
        render :show
      end

      def restore
        @return.restore!
        render :show
      end

      private
        def set_return
          @return = HighlightReturn.of(Current.user).find_by!(annotation_id: params[:id])
        end
    end
  end
end
