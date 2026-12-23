module Api
  module V1
    module Admin
      class TrashController < BaseController
        before_action :set_entry, only: %i[ restore destroy ]

        def index
          @entries = paginate(Trash.entries.includes(book: { cover_attachment: :blob }).order(created_at: :desc, id: :desc))
          @removers = Trash.removers(@entries)
        end

        def restore
          @path = Trash.restore!(@entry)
        rescue Trash::Refused, SystemCallError => error
          render_error :unprocessable_content, "restore_refused", error.message
        end

        def destroy
          Trash.delete!(@entry)
          head :no_content
        end

        private
          def set_entry
            @entry = Trash.entries.find(params[:id])
          end
      end
    end
  end
end
