module Books
  class EpubRepairsController < Admin::BaseController
    rate_limit to: 10, within: 1.minute, only: :create

    def create
      @book = Book.present.where(removed_at: nil).find_by!(id: params[:book_id], format: "epub")
      return head :forbidden unless @book.library.writable?

      EpubRepairJob.perform_later(@book, Current.user)
      respond_to do |format|
        format.turbo_stream { render turbo_stream: turbo_stream.replace(helpers.dom_id(@book, :epub_repair), partial: "epub_repairs/panel", locals: { book: @book, repair: nil, queued: true }) }
        format.html { redirect_to book_path(@book), notice: t(".queued") }
      end
    end
  end
end
