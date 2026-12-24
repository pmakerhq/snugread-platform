module Api
  module V1
    # Where a SharedGoal of a book can stop.
    class StoppingPointsController < BaseController
      def index
        @stops = SharedGoal::StoppingPoints.new(Book.browsable.find(params[:book_id]))
      end
    end
  end
end
