module Api
  module V1
    # The dictionaries that can answer for a book: nothing to look words up in, no button.
    class DictionariesController < BaseController
      def index
        Dictionaries.prepare
        @dictionaries = Dictionaries.for(Book.browsable.find(params[:book_id]))
      end
    end
  end
end
