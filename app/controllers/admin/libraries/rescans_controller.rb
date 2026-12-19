module Admin
  module Libraries
    class RescansController < Admin::BaseController
      rate_limit to: 10, within: 1.minute, only: :create, with: -> { redirect_back_or_to admin_libraries_path, alert: t("admin.libraries.rescans.create.rate_limited") }

      def create
        library = Library.find(params[:library_id])
        LibraryScanJob.perform_later(library)
        redirect_back_or_to admin_library_path(library), notice: t(".queued")
      end
    end
  end
end
