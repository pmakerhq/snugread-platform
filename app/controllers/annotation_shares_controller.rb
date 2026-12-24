# "Share with other readers" under a note: a Turbo Frame, in the reader and on the book page. The author's notes only.
class AnnotationSharesController < ApplicationController
  include SharingName

  rate_limit to: 120, within: 1.minute, except: :show, by: -> { Current.user.id }, with: -> { head :too_many_requests }

  before_action :set_annotation

  def show
  end

  def update
    Annotation.transaction do
      save_name
      @annotation.update!(shared: true)
    end
    answer
  rescue ActiveRecord::RecordInvalid
    # The name is missing or refused: asked for in place.
    Current.user.restore_attributes
    @ask_name = true
    render :show, status: :unprocessable_content
  end

  def destroy
    @annotation.update!(shared: false)
    answer
  end

  private
    def set_annotation
      @annotation = Current.user.annotations.where(book: Book.browsable).find_by!(id: params[:annotation_id], book_id: params[:book_id])
    end

    def answer
      redirect_to turbo_frame_request? ? book_annotation_share_path(@annotation.book, @annotation) : book_path(@annotation.book), status: :see_other
    end
end
