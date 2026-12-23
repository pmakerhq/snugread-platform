module Api
  module V1
    class ReadingListBooksController < BaseController
      self.default_rate_limit = false
      api_rate_limit to: 120, name: "write"

      before_action :set_reading_list

      # Adds the book, or moves it when it is already in the list.
      def update
        position = params[:position]
        return render_error :unprocessable_content, "unprocessable", I18n.t("api.errors.invalid_position") unless position.nil? || position.is_a?(Integer)

        # A removed book stays in the lists it is in, and can still move.
        book = @reading_list.books.find_by(id: params[:book_id]) || Book.browsable.find(params[:book_id])
        @reading_list.add(book, position: position)
        @reading_list.reload
        render "api/v1/reading_lists/show"
      end

      # Works for removed books too.
      def destroy
        @reading_list.reading_list_items.find_by!(book_id: params[:book_id]).destroy!
        head :no_content
      end

      private
        def set_reading_list
          @reading_list = Current.user.reading_lists.find(params[:reading_list_id])
        end
    end
  end
end
