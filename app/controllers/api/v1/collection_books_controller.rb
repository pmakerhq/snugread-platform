module Api
  module V1
    class CollectionBooksController < BaseController
      self.default_rate_limit = false
      api_rate_limit to: 120, name: "write"

      before_action :set_collection

      # Adding a book already in the collection is not an error.
      def update
        @collection.add(Book.browsable.find(params[:book_id]))
        @collection.reload
        render "api/v1/collections/show"
      end

      # Works for removed books too.
      def destroy
        @collection.collection_books.find_by!(book_id: params[:book_id]).destroy!
        head :no_content
      end

      private
        def set_collection
          @collection = Current.user.collections.find(params[:collection_id])
        end
    end
  end
end
