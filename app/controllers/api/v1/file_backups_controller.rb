module Api
  module V1
    # Copies of a book's file taken before SnugRead wrote metadata into it: what a restore can go back to.
    class FileBackupsController < BaseController
      before_action :require_admin

      def index
        book = Book.where(removed_at: nil).find(params[:book_id])
        @backups = paginate(book.file_backups.where(reason: "write_back").order(id: :desc))
        @changes = BookChange.where(file_backup: @backups).order(:id).group_by(&:file_backup_id)
      end
    end
  end
end
