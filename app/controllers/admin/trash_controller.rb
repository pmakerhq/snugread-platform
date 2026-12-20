module Admin
  # Removed books, until they are restored, deleted for good, or purged after Trash.days.
  class TrashController < BaseController
    before_action :set_entry, only: %i[ restore destroy ]
    helper_method :title_for

    def index
      @pagy, @entries = pagy(:offset, Trash.entries.includes(book: [ :library, { cover_attachment: :blob } ]).order(created_at: :desc, id: :desc), limit: 25)
      @size = Trash.size
      @removers = User.where(id: @entries.filter_map { it.details["removed_by_id"] }).index_by(&:id)
    end

    def restore
      path = Trash.restore!(@entry)
      redirect_to admin_trash_index_path, notice: t(".restored", title: title_for(@entry), path: path)
    rescue Trash::Refused, SystemCallError => e
      redirect_to admin_trash_index_path, alert: e.message
    end

    def destroy
      title = title_for(@entry)
      Trash.delete!(@entry)
      redirect_to admin_trash_index_path, notice: t(".deleted", title: title)
    end

    private
      def set_entry
        @entry = Trash.entries.find(params[:id])
      end

      def title_for(entry) = entry.book&.title.presence || entry.details["title"].presence || File.basename(entry.original_path)
  end
end
