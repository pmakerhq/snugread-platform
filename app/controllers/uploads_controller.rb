class UploadsController < ApplicationController
  before_action -> { head :forbidden unless Current.user.can_upload? }
  before_action :set_library
  rate_limit to: 120, within: 1.minute, only: :create, by: -> { Current.user.id }

  def new
    @libraries = Library.managed.order(:name)
  end

  # JSON: one file per request, already received in chunks by ResumableUpload (the Stimulus
  # controller) or in the request itself. HTML: every file of the plain form.
  def create
    files = Array(params[:files]).grep(ActionDispatch::Http::UploadedFile)
    respond_to do |format|
      format.json do
        result = if files.first
          store(files.first)
        else
          ResumableUpload.take(params[:upload_id], filename: params[:filename]) { |file| store(file) }
        end
        result ||= BookUpload::Result.new(:invalid, t(params[:upload_id] ? "uploads.results.incomplete" : "uploads.results.no_file"), nil)
        render json: { status: result.status.to_s, message: result.message, book_id: result.book&.id },
               status: { created: :created, duplicate: :conflict, invalid: :unprocessable_content }.fetch(result.status)
      end
      format.html do
        @results = files.map { |file| [ file.original_filename, store(file) ] }
        redirect_to new_library_upload_path(@library), alert: t("uploads.results.no_file") if @results.empty?
      end
    end
  rescue ResumableUpload::Busy
    head :locked
  end

  private
    def store(file) = BookUpload.new(library: @library, file: file).call

    def set_library
      @library = Library.managed.find_by(id: params[:library_id]) || render_not_found
    end
end
