module Api
  module V1
    # What the web app stores as an Annotation: a highlight with an optional note.
    class HighlightsController < BaseController
      include IncrementalSync

      self.default_rate_limit = false
      api_rate_limit to: 600, name: "read", only: :index
      api_rate_limit to: 120, name: "write", except: :index

      before_action :set_highlight, only: %i[ update destroy ]

      def index
        @highlights = sync_page(Annotation)
      end

      # Generated clients send null for the fields they leave out, so null means not given.
      def create
        book = Book.browsable.find(params.expect(:book_id))
        @highlight = Current.user.annotations.create_once!(book: book, locator: locator_param, **params.permit(:uuid, :text, :color, :note).compact.to_h.symbolize_keys)
        render :show, status: @highlight.previously_new_record? ? :created : :ok
      end

      def update
        @highlight.update!(params.permit(:color, :note).compact)
        render :show
      end

      def destroy
        @highlight.destroy!
        head :no_content
      end

      private
        def set_highlight
          @highlight = Current.user.annotations.where(book: Book.browsable).find(params[:id])
        end
    end
  end
end
