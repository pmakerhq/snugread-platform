module Api
  module V1
    # How long a book takes the token's user, at their own pace. The web reader shows the time left in the chapter with it.
    class ReadingTimesController < BaseController
      def show
        @book = Book.browsable.find(params[:book_id])
        @pace = ReadingPace.new(Current.user)
      end
    end
  end
end
