module Api
  module V1
    class ReadingListsController < BaseController
      include IncrementalSync

      self.default_rate_limit = false
      api_rate_limit to: 600, name: "read", only: :index
      api_rate_limit to: 120, name: "write", except: :index

      before_action :set_reading_list, only: %i[ update destroy ]

      def index
        @reading_lists = sync_page(ReadingList.preload(:reading_list_items))
      end

      def create
        @reading_list = Current.user.reading_lists.create_once!(**params.permit(:uuid, :name, :description).to_h.symbolize_keys)
        render :show, status: @reading_list.previously_new_record? ? :created : :ok
      end

      # Generated clients send null for the fields they leave out, so null means unchanged.
      def update
        @reading_list.update!(params.permit(:name, :description).compact)
        render :show
      end

      # Deletes the list only: books stay in their libraries.
      def destroy
        @reading_list.destroy!
        head :no_content
      end

      private
        def set_reading_list
          @reading_list = Current.user.reading_lists.find(params[:id])
        end
    end
  end
end
