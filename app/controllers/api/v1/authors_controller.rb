module Api
  module V1
    class AuthorsController < BaseController
      include BookListing

      before_action :set_author, only: %i[ show books ]
      before_action :refuse_unknown_status, only: :books

      def index
        @authors = paginate_by_offset(Author.browsable.order(Arel.sql("sort_name COLLATE NOCASE, id")))
        @counts = Author.book_counts(@authors.map(&:id))
      end

      def show
        @counts = Author.book_counts([ @author.id ])
      end

      def books
        render_books filter_by_read_status(@author.browsable_books).grouped_by_series
      end

      private
        def set_author
          @author = Author.browsable.find(params[:id])
        end
    end
  end
end
