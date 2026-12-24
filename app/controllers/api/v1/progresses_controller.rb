module Api
  module V1
    class ProgressesController < BaseController
      include IncrementalSync
      include ClientTimes

      self.default_rate_limit = false
      api_rate_limit to: 600, name: "read", only: %i[ index show ]
      api_rate_limit to: 120, name: "write", only: :update

      def index
        scope = Current.user.reading_progresses.order(:updated_at, :id)
        since = updated_since
        scope = scope.where(ReadingProgress.arel_table[:updated_at].gt(since)) if since
        @server_time = sync_time
        @progresses = paginate(scope)
      end

      def show
        @progress = Current.user.reading_progresses.find_by!(book_id: params[:book_id])
        stale?(etag: @progress, last_modified: @progress.updated_at)
      end

      def update
        book = Book.find(params[:book_id])
        @progress = ReadingProgress.save_for!(user: Current.user, book: book, locator: locator_param,
          percentage: params[:percentage], device_name: params[:device_name].presence, **offline_reading_params(book))
        render :show
      end
    end
  end
end
