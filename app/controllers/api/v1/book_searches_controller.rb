module Api
  module V1
    # The exact search of the search page, with the places the words are at.
    class BookSearchesController < BaseController
      DEFAULT_PER_PAGE = 20
      # Finding the passages reads the whole text of each book.
      MAX_PER_PAGE = 50

      self.default_rate_limit = false
      api_rate_limit to: 60

      def index
        query = params.expect(:q).to_s.squish
        return render_invalid(%w[ q ]) if query.length > ClosestBooksController::MAX_LENGTH

        expression = Search::Query.new(query).to_fts
        @books = paginate_by_offset(expression ? BookSearchEntry.matching(Book.browsable.with_api_data, expression) : [])
        whole = ActiveModel::Type::Boolean.new.cast(params[:whole])
        @passages = @books.to_h { |book| [ book.id, Search::Passages.new(book, expression, user: Current.user, whole:).locators ] }
      end

      private
        def per_page = (params[:per_page].presence || DEFAULT_PER_PAGE).to_i.clamp(1, MAX_PER_PAGE)
    end
  end
end
