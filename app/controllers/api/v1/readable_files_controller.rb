module Api
  module V1
    # The file of a book in a format native clients open (ReadableFile), converted on request.
    class ReadableFilesController < BaseController
      self.default_rate_limit = false
      api_rate_limit to: 600, name: "read", only: :show
      api_rate_limit to: 120, name: "write", only: :create
      api_rate_limit to: 60, name: "download", only: :download

      include RangeFileSending

      before_action :set_book

      def show
        @readable_file = ReadableFile.for(@book)
      end

      def create
        @readable_file = ReadableFile.request_for(@book)
        render :show, status: @readable_file.ready? ? :ok : :accepted
      end

      def download
        file = ReadableFile.for(@book)
        path = file.path if file.ready?
        return render_error :conflict, "not_ready", I18n.t("api.errors.not_ready") unless path
        return unless stale?(etag: file.checksum)

        file.record_access
        send_range_file path, type: Book::CONTENT_TYPES.fetch(file.format), disposition: "attachment", filename: @book.download_name(file.format)
      end

      private
        def set_book
          @book = Book.find(params[:book_id])
          render_error :not_found, "not_found", I18n.t("api.errors.file_unavailable") unless @book.readable_path
        end
    end
  end
end
