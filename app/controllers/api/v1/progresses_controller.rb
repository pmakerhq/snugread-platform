module Api
  module V1
    class ProgressesController < BaseController
      self.default_rate_limit = false
      api_rate_limit to: 600, name: "read", only: %i[ index show ]
      api_rate_limit to: 120, name: "write", only: :update

      class InvalidUpdatedSince < StandardError; end

      rescue_from InvalidUpdatedSince do
        render_error :unprocessable_content, "invalid_updated_since", "updated_since must be an ISO 8601 time that is not in the future"
      end

      def index
        scope = Current.user.reading_progresses.order(:updated_at, :id)
        scope = scope.where(ReadingProgress.arel_table[:updated_at].gt(updated_since)) if params[:updated_since].present?
        @server_time = Time.current
        @progresses = paginate(scope)
      end

      def show
        @progress = Current.user.reading_progresses.find_by!(book_id: params[:book_id])
        stale?(etag: @progress, last_modified: @progress.updated_at)
      end

      def update
        book = Book.find(params[:book_id])
        locator = params[:locator]
        locator = locator.to_unsafe_h if locator.is_a?(ActionController::Parameters)
        @progress = ReadingProgress.save_for!(user: Current.user, book: book, locator: locator,
          percentage: params[:percentage], device_name: params[:device_name].presence)
        render :show
      end

      private
        def updated_since
          time = Time.iso8601(params[:updated_since].to_s)
          raise ArgumentError, "in the future" if time > Time.current

          time
        rescue ArgumentError
          raise InvalidUpdatedSince
        end
    end
  end
end
