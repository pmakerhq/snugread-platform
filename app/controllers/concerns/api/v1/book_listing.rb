module Api
  module V1
    # Pages of books in a browsing order, with the `status` filter of the web lists.
    module BookListing
      extend ActiveSupport::Concern
      include ReadStatusFilter

      private
        def render_books(books)
          @books = paginate_by_offset(books.with_api_data)
          render "api/v1/books/page"
        end

        # The web ignores an unknown status; a client gets an error instead of an unfiltered list.
        def refuse_unknown_status
          render_invalid(%w[ status ]) if params[:status].present? && ReadStatusFilter::FILTERS.exclude?(params[:status])
        end
    end
  end
end
