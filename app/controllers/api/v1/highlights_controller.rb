module Api
  module V1
    # What the web app stores as an Annotation: a highlight with an optional note.
    class HighlightsController < BaseController
      include IncrementalSync
      include ClientTimes

      self.default_rate_limit = false
      api_rate_limit to: 600, name: "read", only: %i[ index search export ]
      api_rate_limit to: 120, name: "write", except: %i[ index search export ]

      before_action :set_highlight, only: %i[ update destroy ]

      def index
        @highlights = sync_page(Annotation)
      end

      # The Highlights page. A client that syncs everything can search its own copy instead.
      def search
        @highlights = paginate_by_offset(highlight_search.relation)
      end

      def export
        markdown = AnnotationMarkdown.new(annotations: highlight_search.by_title)
        send_data markdown.to_s, type: "text/markdown", filename: markdown.filename
      end

      # Generated clients send null for the fields they leave out, so null means not given.
      def create
        book = Book.browsable.find(params.expect(:book_id))
        @highlight = Current.user.annotations.create_once!(book: book, locator: locator_param, **{ created_at: client_time(params[:created_at], book) }.compact,
          **params.permit(:uuid, :text, :color, :note).compact.to_h.symbolize_keys)
        render :show, status: @highlight.previously_new_record? ? :created : :ok
      end

      def update
        @highlight.update!(params.permit(:color, :note, :shared).compact)
        render :show
      end

      def destroy
        @highlight.destroy!
        head :no_content
      end

      private
        def highlight_search = HighlightSearch.new(Current.user, query: params[:q], book_id: params[:book_id])

        def set_highlight
          @highlight = Current.user.annotations.where(book: Book.browsable).find(params[:id])
        end
    end
  end
end
