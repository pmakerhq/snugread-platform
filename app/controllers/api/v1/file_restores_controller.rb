module Api
  module V1
    class FileRestoresController < BaseController
      api_rate_limit to: 10, name: "restore", only: :create

      before_action :require_admin

      def create
        book = Book.where(removed_at: nil).find(params[:book_id])
        backup = book.file_backups.where(reason: "write_back").find(params.expect(:file_backup_id))
        return read_only_library unless book.library.writable?

        Books::FileRestore.call(book, backup)
        @book = Book.with_api_data.find(book.id)
        render "api/v1/books/show"
      rescue Books::FileRestore::Refused, FileBackups::Error, SystemCallError => e
        unprocessable e.message
      end
    end
  end
end
