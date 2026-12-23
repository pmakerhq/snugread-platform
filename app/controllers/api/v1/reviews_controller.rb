module Api
  module V1
    # The review queue: AI suggestions waiting for an admin. A review has the id of its book.
    class ReviewsController < BaseController
      MAX_ACCEPTED = 100

      before_action :require_admin
      before_action :set_book, only: %i[ accept reject ]

      def index
        @books = paginate(Book.awaiting_review.includes(:library, :authors).with_api_data.order(:updated_at, :id))
      end

      def accept
        return unprocessable(I18n.t("reviews.accept.refused")) unless Books::Review.accept(@book)

        render_book
      end

      def reject
        Books::Review.reject(@book)
        render_book
      end

      # Only the suggestions the client names, so nothing is accepted unseen.
      def accept_all
        ids = Array(params.expect(book_ids: [])).map(&:to_i).uniq
        return unprocessable(I18n.t("api.errors.too_many_suggestions", max: MAX_ACCEPTED)) if ids.size > MAX_ACCEPTED

        @accepted, @refused = Book.awaiting_review.where(id: ids).order(:id).partition { |book| Books::Review.accept(book) }
      end

      private
        def set_book
          @book = Book.awaiting_review.find(params[:id])
        end

        def render_book
          @book = Book.with_api_data.find(@book.id)
          render "api/v1/books/show"
        end
    end
  end
end
