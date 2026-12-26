module Api
  module V1
    # One file per request (in the request, or sent before in chunks to ResumableUpload), by any signed-in user, into a managed library. A duplicate is a 200 with the
    # book already there, so an upload whose answer was lost can be sent again.
    class UploadsController < BaseController
      self.default_rate_limit = false
      api_rate_limit to: 120
      before_action -> { forbidden unless Current.user.can_upload? }

      def create
        library = Library.managed.find(params[:library_id])
        file = params[:file]
        if params[:upload_id].present?
          @result = ResumableUpload.take(params[:upload_id], filename: params.require(:filename)) { |sent| store(library, sent) }
          return render_error(:unprocessable_content, "upload_incomplete", I18n.t("uploads.results.incomplete")) unless @result
        else
          return invalid(I18n.t("uploads.results.no_file")) unless file.is_a?(ActionDispatch::Http::UploadedFile)

          @result = store(library, file)
        end
        return invalid(@result.message) unless @result.book

        render status: @result.created? ? :created : :ok
      rescue ResumableUpload::Busy
        render_error(:locked, "upload_busy", I18n.t("uploads.results.busy"))
      end

      private
        def store(library, file) = BookUpload.new(library: library, file: file).call
        def invalid(message) = render_error(:unprocessable_content, "invalid_file", message)
    end
  end
end
