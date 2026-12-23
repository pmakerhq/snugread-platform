module Api
  module V1
    class EpubRepairsController < BaseController
      api_rate_limit to: 10, name: "repair", only: :create

      before_action :require_admin

      def index
        return render_invalid(%w[ status ]) unless params[:status].presence.in?([ nil, *EpubRepair::STATUSES ])

        scope = EpubRepair.includes(:book).recent
        scope = scope.where(status: params[:status]) if params[:status].present?
        scope = scope.where(book_id: Book.where(library_id: params[:library_id]).select(:id)) if params[:library_id].present?
        @repairs = paginate(scope)
      end

      def show
        @repair = EpubRepair.find(params[:id])
      end

      # The pending row is what clients poll; EpubRepairJob picks it up.
      def create
        book = Book.present.where(removed_at: nil).find_by!(id: params[:book_id], format: "epub")
        return read_only_library unless book.library.writable?

        @repair = book.epub_repairs.pending.first || book.epub_repairs.create!(user: Current.user)
        EpubRepairJob.perform_later(book, Current.user)
        render :show, status: :accepted
      end
    end
  end
end
