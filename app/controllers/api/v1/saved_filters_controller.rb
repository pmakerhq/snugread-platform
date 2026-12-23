module Api
  module V1
    # Private to their owner: every lookup goes through Current.user so other users get a 404.
    class SavedFiltersController < BaseController
      before_action :set_saved_filter, only: %i[ show update destroy ]

      def index
        @saved_filters = paginate_by_offset(Current.user.saved_filters.order(Arel.sql("name COLLATE NOCASE, id")))
      end

      def show
      end

      def create
        filter = params[:filter].presence || {}
        return render_invalid(%w[ filter ]) unless filter.respond_to?(:to_unsafe_h) || filter == {}

        rejected = BookFilter.rejected_keys(filter)
        return render_invalid(rejected) if rejected.any?

        @saved_filter = Current.user.saved_filters.create!(name: params.permit(:name)[:name], params: BookFilter.new(filter).to_params)
        render :show, status: :created
      end

      def update
        @saved_filter.update!(name: params.permit(:name)[:name])
        render :show
      end

      def destroy
        @saved_filter.destroy!
        head :no_content
      end

      private
        def set_saved_filter
          @saved_filter = Current.user.saved_filters.find(params[:id])
        end
    end
  end
end
