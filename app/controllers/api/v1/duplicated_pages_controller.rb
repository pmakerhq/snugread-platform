module Api
  module V1
    # The "Duplicated pages" report of a comic, for information.
    class DuplicatedPagesController < BaseController
      def index
        book = Book.listable.find(params[:book_id])
        @flags = Books::DuplicatedPages.call([ book ])[book.id] || []
      end
    end
  end
end
