module Api
  module V1
    # `time_zone` (IANA name) sets where days, evenings and years begin; the server's zone (UTC) without it.
    module ReaderTimeZone
      extend ActiveSupport::Concern

      included do
        around_action :use_reader_time_zone
      end

      private
        def use_reader_time_zone(&)
          name = params[:time_zone].presence
          zone = name.nil? ? Time.zone : (ActiveSupport::TimeZone[name] if name.is_a?(String))
          zone ? Time.use_zone(zone, &) : render_invalid(%w[ time_zone ])
        end
    end
  end
end
