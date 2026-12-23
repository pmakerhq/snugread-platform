module Api
  module V1
    class CollectionsController < BaseController
      include IncrementalSync

      self.default_rate_limit = false
      api_rate_limit to: 600, name: "read", only: :index
      api_rate_limit to: 120, name: "write", except: :index

      before_action :set_collection, only: %i[ update destroy ]

      def index
        @collections = sync_page(Collection.preload(:collection_books))
      end

      def create
        @collection = Current.user.collections.create_once!(**params.permit(:uuid, :name, :description).to_h.symbolize_keys)
        render :show, status: @collection.previously_new_record? ? :created : :ok
      end

      # Generated clients send null for the fields they leave out, so null means unchanged.
      def update
        @collection.update!(params.permit(:name, :description).compact)
        render :show
      end

      # Deletes the grouping only: books stay in their libraries.
      def destroy
        @collection.destroy!
        head :no_content
      end

      private
        def set_collection
          @collection = Current.user.collections.find(params[:id])
        end
    end
  end
end
