module Api
  module V1
    class ReadStatusesController < BaseController
      include IncrementalSync
      include ClientTimes

      self.default_rate_limit = false
      api_rate_limit to: 600, name: "read", only: %i[ index show ]
      api_rate_limit to: 120, name: "write", only: %i[ update destroy ]

      before_action :set_book, except: :index

      def index
        @read_statuses = sync_page(ReadStatus)
      end

      def show
        @read_status = Current.user.read_statuses.find_by!(book: @book)
      end

      def update
        @read_status = ReadStatus.set(user: Current.user, book: @book, status: params[:status].to_s,
          at: client_time(params[:chosen_at], @book) || Time.current)
        render :show
      end

      def destroy
        ReadStatus.clear(user: Current.user, book: @book)
        head :no_content
      end

      private
        def set_book
          @book = Book.browsable.find(params[:book_id])
        end
    end
  end
end
