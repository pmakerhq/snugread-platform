module Api
  module V1
    # The names a user has met in a book (Books::Characters).
    class CharactersController < BaseController
      def index
        @characters = Books::Characters.new(book: Book.browsable.find(params[:book_id]), user: Current.user)
      end
    end
  end
end
