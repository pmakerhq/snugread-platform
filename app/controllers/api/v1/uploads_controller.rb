module Api
  module V1
    # One file per request, by any signed-in user, into a managed library. A duplicate is a 200 with the
    # book already there, so an upload whose answer was lost can be sent again.
    class UploadsController < BaseController
      self.default_rate_limit = false
      api_rate_limit to: 120

      def create
        library = Library.managed.find(params[:library_id])
        file = params[:file]
        return invalid(I18n.t("uploads.results.no_file")) unless file.is_a?(ActionDispatch::Http::UploadedFile)

        @result = BookUpload.new(library: library, file: file).call
        return invalid(@result.message) unless @result.book

        render status: @result.created? ? :created : :ok
      end

      private
        def invalid(message) = render_error(:unprocessable_content, "invalid_file", message)
    end
  end
end
