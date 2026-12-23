module Api
  module V1
    # Looks up a book's missing metadata in the background; show is what clients poll.
    class BookEnrichmentsController < BaseController
      api_rate_limit to: 10, name: "enrichment", only: :create

      before_action :require_admin
      before_action :set_book

      def show
      end

      def create
        MetadataEnrichmentJob.perform_later(@book.id)
        render :show, status: :accepted
      end

      private
        def set_book
          @book = Book.browsable.find(params[:book_id])
        end
    end
  end
end
