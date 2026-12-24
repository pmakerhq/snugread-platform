module Api
  module V1
    # The books closest to what a reader describes: Search::Closest, as on the search page.
    class ClosestBooksController < BaseController
      MAX_LENGTH = 500

      self.default_rate_limit = false
      api_rate_limit to: 60

      def index
        query = params.expect(:q).to_s.squish
        return render_invalid(%w[ q ]) if query.length > MAX_LENGTH

        @search = Search::Closest.new(query, user: Current.user)
        ActiveRecord::Associations::Preloader.new(records: @search.matches.map(&:book), associations: [ :series, :tags, { book_authors: :author } ]).call
      end
    end
  end
end
