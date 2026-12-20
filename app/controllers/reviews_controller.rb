# The review queue: AI identification answers no catalogue confirmed (or every answer of a bulk
# "Identify"), each beside the book's current metadata and the path its file would move to.
class ReviewsController < ApplicationController
  include Pagy::Method

  before_action :require_admin
  before_action :set_book, only: %i[ accept reject ]

  def index
    @pagy, @books = pagy(:offset, queue.includes(:library, :series, :authors).with_attached_cover.order(:updated_at, :id), limit: 20)
  end

  def accept
    if Books::Review.accept(@book)
      reviewed t(".accepted", title: @book.title)
    else
      respond_to do |format|
        format.turbo_stream { render turbo_stream: toast(t(".refused"), :danger), status: :unprocessable_content }
        format.html { redirect_to reviews_path, alert: t(".refused") }
      end
    end
  end

  def reject
    Books::Review.reject(@book)
    reviewed t(".rejected", title: @book.title)
  end

  def accept_all
    accepted = queue.where(id: Array(params[:book_ids]).map(&:to_i)).count { Books::Review.accept(_1) }
    redirect_to reviews_path, notice: t(".accepted", count: accepted)
  end

  private
    def require_admin
      head :forbidden unless Current.user.admin?
    end

    def queue = Book.awaiting_review

    def set_book
      @book = queue.find(params[:id])
    end

    def toast(message, tone) = turbo_stream.append("toasts", renderable: Sr::ToastComponent.new(title: message, tone:))

    # Turbo drops the card and shows a toast, and the empty state once the queue is empty.
    def reviewed(message)
      respond_to do |format|
        format.turbo_stream do
          streams = [ turbo_stream.remove(helpers.dom_id(@book, :review)), toast(message, :success) ]
          streams << turbo_stream.replace("review_list", partial: "reviews/empty") if queue.none?
          render turbo_stream: streams
        end
        format.html { redirect_to reviews_path, notice: message }
      end
    end
end
