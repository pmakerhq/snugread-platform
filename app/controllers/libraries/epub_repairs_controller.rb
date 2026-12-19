module Libraries
  # "Repair all EPUBs": one job per EPUB of a writable library, run one at a time per library.
  class EpubRepairsController < Admin::BaseController
    rate_limit to: 10, within: 1.minute, only: :create

    def create
      library = Library.find(params[:library_id])
      return head :forbidden unless library.writable?

      books = EpubRepair.unrepaired_books(library)
      ActiveJob.perform_all_later(books.map { |book| EpubRepairJob.new(book, Current.user) })
      redirect_to library_path(library.slug), notice: t(".queued", count: books.size)
    end
  end
end
