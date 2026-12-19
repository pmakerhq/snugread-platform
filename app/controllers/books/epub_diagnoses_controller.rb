module Books
  # Read-only check of an EPUB, rendered in a Turbo Frame on the book page.
  class EpubDiagnosesController < Admin::BaseController
    def show
      @book = Book.present.where(removed_at: nil).find_by!(id: params[:book_id], format: "epub")
      @issues = Epub::Diagnosis.call(@book.absolute_path)
    rescue Epub::Package::Error, SystemCallError
      @unreadable = true
    end
  end
end
