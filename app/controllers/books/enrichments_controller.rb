module Books
  class EnrichmentsController < ApplicationController
    before_action :require_admin
    rate_limit to: 10, within: 1.minute, only: :create

    def create
      book = Book.browsable.find(params[:book_id])
      MetadataEnrichmentJob.perform_later(book.id)
      respond_to do |format|
        format.turbo_stream { render turbo_stream: turbo_stream.replace(helpers.dom_id(book, :enrichment), partial: "books/enrichment", locals: { book: book, queued: true }), status: :accepted }
        format.html { redirect_to book_path(book), notice: t(".queued") }
      end
    end

    private
      def require_admin
        head :forbidden unless Current.user.admin?
      end
  end
end
