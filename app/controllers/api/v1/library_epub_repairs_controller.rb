module Api
  module V1
    # Repairs every EPUB of a library; each book gets its own repair to follow.
    class LibraryEpubRepairsController < BaseController
      api_rate_limit to: 10, name: "repair"

      before_action :require_admin

      def create
        library = Library.find(params[:library_id])
        return read_only_library unless library.writable?

        render json: { queued_count: EpubRepair.enqueue_all(library, Current.user) }, status: :accepted
      end
    end
  end
end
