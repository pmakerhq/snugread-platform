module Api
  module V1
    # The exact search of the search page, with the places the words are at.
    class BookSearchesController < BaseController
      DEFAULT_PER_PAGE = 20
      # Finding the passages reads the whole text of each book.
      MAX_PER_PAGE = 50
      # Anything else is a mistake of the client, never a yes: the end of a story is at stake.
      WHOLE = { "true" => true, "1" => true, "false" => false, "0" => false }.freeze

      self.default_rate_limit = false
      api_rate_limit to: 60

      def index
        query = params.expect(:q).to_s.squish
        return render_invalid(%w[ q ]) if query.length > ClosestBooksController::MAX_LENGTH

        whole = WHOLE.fetch(params[:whole].presence || "false") { return render_invalid(%w[ whole ]) }
        search = Search::Query.new(query)
        @books = paginate_by_offset(search.blank? ? [] : BookSearchEntry.matching(Book.browsable.with_api_data, search.to_fts))
        @passages = @books.to_h { |book| [ book.id, Search::Passages.new(book, search, user: Current.user, whole:).locators ] }
      end
    end
  end
end
