# A user's highlights of one book. JSON feeds the reader (draw, create, edit, delete), HTML feeds the
# reader panel and the book page, Markdown is the export. Everything is scoped to the current user.
class AnnotationsController < ApplicationController
  rate_limit to: 120, within: 1.minute, only: %i[ create update destroy ], by: -> { Current.user&.id || request.remote_ip },
    with: -> { head :too_many_requests }

  rescue_from ActionDispatch::Http::Parameters::ParseError do
    render json: { errors: [ "Invalid JSON" ] }, status: :unprocessable_content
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

  def create
    annotation = annotations.new(permitted)
    save annotation, status: :created
  end

  def update
    @annotation.assign_attributes(params.permit(:color, :note))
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
      @annotation = annotations.find(params[:id])
    end

    def annotations = Current.user.annotations.where(book: @book)

    def permitted
      locator = params[:locator]
      locator = locator.to_unsafe_h if locator.is_a?(ActionController::Parameters)
      params.permit(:text, :color, :note).merge(locator: locator)
    end

    def save(annotation, status:)
      if annotation.save
        render json: payload(annotation), status: status
      else
        render json: { errors: annotation.errors.full_messages }, status: :unprocessable_content
      end
    end

    def payload(annotation)
      annotation.slice(:id, :locator, :text, :color, :note)
    end
end
