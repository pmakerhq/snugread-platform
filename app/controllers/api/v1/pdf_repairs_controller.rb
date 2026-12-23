module Api
  module V1
    # The repair of a damaged PDF; show is what clients poll.
    class PdfRepairsController < BaseController
      api_rate_limit to: 10, name: "repair", only: :create

      before_action :require_admin
      before_action :set_book

      def show
        render_state :ok
      end

      def create
        return unprocessable(I18n.t("api.errors.not_a_damaged_pdf")) unless @book.repairable_pdf?
        return read_only_library unless @book.library.writable?

        unless running?
          @book.track(:repairing)
          PdfRepairJob.perform_later(@book, I18n.locale.to_s)
        end
        render_state :accepted
      end

      private
        def set_book
          @book = Book.where(removed_at: nil).find(params[:book_id])
        end

        def running? = @book.live_state == :repairing

        def render_state(status)
          render json: { book_id: @book.id, running: running?, repairable: @book.repairable_pdf? && @book.library.writable? }, status: status
        end
    end
  end
end
