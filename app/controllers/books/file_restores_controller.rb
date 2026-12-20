module Books
  # "Restore this file" in a book's change history.
  class FileRestoresController < Admin::BaseController
    rate_limit to: 10, within: 1.minute, only: :create

    def create
      book = Book.where(removed_at: nil).find(params[:book_id])
      backup = book.file_backups.where(reason: "write_back").find(params[:file_backup_id])
      Books::FileRestore.call(book, backup)
      redirect_to book_path(book), notice: t(".restored")
    rescue Books::FileRestore::Refused, FileBackups::Error, SystemCallError => e
      redirect_to book_path(book), alert: t(".failed", error: e.message)
    end
  end
end
