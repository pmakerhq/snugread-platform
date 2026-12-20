module Books
  class PdfRepairsController < Admin::BaseController
    rate_limit to: 10, within: 1.minute, only: :create

    # The pill switches to "Repairing" at once; PdfRepairJob reports the outcome as a toast.
    def create
      book = Book.where(removed_at: nil).find(params[:book_id])
      return head :unprocessable_content unless book.repairable_pdf? && book.library.writable? && book.live_state != :repairing

      book.track(:repairing)
      # ponytail: a short delay lets the page we redirect to subscribe before a fast outcome is
      # broadcast; persist the outcome if toasts still get missed.
      PdfRepairJob.set(wait: 2.seconds).perform_later(book, I18n.locale.to_s)
      redirect_back_or_to book_path(book), notice: t(".queued")
    end
  end
end
