module Api
  module V1
    # Read-only check of an EPUB.
    class EpubDiagnosesController < BaseController
      before_action :require_admin

      def show
        book = Book.present.where(removed_at: nil).find_by!(id: params[:book_id], format: "epub")
        render json: { book_id: book.id, issues: Epub::Diagnosis.call(book.absolute_path).map(&:to_h) }
      rescue Epub::Package::Error, SystemCallError
        unprocessable I18n.t("api.errors.unreadable_file")
      end
    end
  end
end
