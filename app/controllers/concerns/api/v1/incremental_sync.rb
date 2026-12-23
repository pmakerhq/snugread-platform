# Lists that accept `updated_since`. Clients send back the `server_time` of the first page the next time.
module Api
  module V1
    module IncrementalSync
      extend ActiveSupport::Concern

      class InvalidUpdatedSince < StandardError; end

      included do
        rescue_from InvalidUpdatedSince do
          render_error :unprocessable_content, "invalid_updated_since", "updated_since must be an ISO 8601 time that is not in the future"
        end
      end

      private
        # Nil without the parameter: the client wants everything.
        def updated_since
          return if params[:updated_since].blank?

          time = Time.iso8601(params[:updated_since].to_s)
          raise ArgumentError, "in the future" if time > Time.current

          time
        rescue ArgumentError
          raise InvalidUpdatedSince
        end

        # A page of the current user's Syncable records.
        def sync_page(model)
          @server_time = Time.current
          paginate(model.sync_for(Current.user, since: updated_since))
        end
    end
  end
end
