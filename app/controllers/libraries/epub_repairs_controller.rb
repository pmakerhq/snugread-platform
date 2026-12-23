module Libraries
  # "Repair all EPUBs": one job per EPUB of a writable library, run one at a time per library.
  class EpubRepairsController < Admin::BaseController
    rate_limit to: 10, within: 1.minute, only: :create

    def create
      library = Library.find(params[:library_id])
      return head :forbidden unless library.writable?

      redirect_to library_path(library.slug), notice: t(".queued", count: EpubRepair.enqueue_all(library, Current.user))
    end
  end
end
