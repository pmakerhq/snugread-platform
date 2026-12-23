# Lists that accept `updated_since`. Clients send back the `server_time` of the first page the next time.
module Api
  module V1
    module IncrementalSync
      extend ActiveSupport::Concern

      class InvalidUpdatedSince < StandardError; end

      # A record is dated when it is written but listed once committed, maybe after waiting for the database (5 seconds at
      # most, see database.yml). `server_time` is this far in the past so that the next sync lists it, at the cost of
      # listing the latest records twice.
      SYNC_OVERLAP = 10.seconds

      included do
        rescue_from InvalidUpdatedSince do
          render_error :unprocessable_content, "invalid_updated_since", I18n.t("api.errors.invalid_updated_since")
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

        def sync_time = SYNC_OVERLAP.ago

        # A page of the current user's Syncable records.
        def sync_page(model)
          @server_time = sync_time
          paginate(model.sync_for(Current.user, since: updated_since))
        end
    end
  end
end
