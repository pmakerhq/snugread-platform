# A user's highlights of one book. JSON feeds the reader (draw, create, edit, delete), HTML feeds the
# reader panel and the book page, Markdown is the export. Everything is scoped to the current user.
class AnnotationsController < ApplicationController
  include OfflineWrites

  rate_limit to: 120, within: 1.minute, only: %i[ create update destroy ], by: -> { Current.user&.id || request.remote_ip },
    with: -> { head :too_many_requests }

  rescue_from ActionDispatch::Http::Parameters::ParseError do
    render json: { errors: [ "Invalid JSON" ] }, status: :unprocessable_content
  end

  rescue_from ClientTimes::Invalid do
    render json: { errors: [ "Invalid time" ] }, status: :unprocessable_content
  end

  before_action :set_book
  before_action :set_annotation, only: %i[ update destroy ]

  def index
    @annotations = annotations.in_reading_order
    respond_to do |format|
      format.html
      format.json { render json: @annotations.map { |annotation| payload(annotation) } }
      format.md do
        export = AnnotationMarkdown.new(book: @book, annotations: @annotations)
        send_data export.to_s, type: "text/markdown", filename: export.filename, disposition: :attachment
      end
    end
  end

  # With a uuid, a create sent again (the answer was lost) answers with the first highlight.
  def create
    existing = annotations.find_by(uuid: params[:uuid].to_s.downcase) if params[:uuid].present?
    return render json: payload(existing) if existing

    save annotations.new(permitted), status: :created
  end

  # previous_note is the note the device was showing: when another device changed it since, both texts are kept.
  def update
    @annotation.assign_attributes(params.permit(:color, :note))
    @annotation.keep_both_notes(params[:previous_note]) if params.key?(:previous_note)
    # Written while the note was private, and shared since from another device: the new text was not meant for others.
    @annotation.shared = false if @annotation.note_changed? && params[:previous_shared] != true
    save @annotation, status: :ok
  end

  def destroy
    @annotation.destroy
    head :no_content
  end

  private
    def set_book
      @book = Book.browsable.find(params[:book_id])
    end

    def set_annotation
      @annotation = annotations.find_by_reference!(params[:id])
    end

    def annotations = Current.user.annotations.where(book: @book)

    def permitted
      locator = params[:locator]
      locator = locator.to_unsafe_h if locator.is_a?(ActionController::Parameters)
      params.permit(:uuid, :text, :color, :note).merge({ locator:, created_at: client_time(params[:created_at], @book) }.compact)
    end

    def save(annotation, status:)
      if annotation.save
        render json: payload(annotation), status: status
      else
        render json: { errors: annotation.errors.full_messages }, status: :unprocessable_content
      end
    end

    def payload(annotation)
      annotation.slice(:id, :uuid, :locator, :text, :color, :note, :shared)
    end
end
