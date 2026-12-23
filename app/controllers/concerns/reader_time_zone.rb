# Days, evenings and years are those of the reader, not of the server (UTC): pages take the browser's time zone
# from a cookie (application.js), the API from the `time_zone` parameter. Without one, the server's applies.
module ReaderTimeZone
  extend ActiveSupport::Concern

  included do
    around_action :use_reader_time_zone
  end

  private
    def use_reader_time_zone(&)
      Time.use_zone(ActiveSupport::TimeZone[cookies[:time_zone].to_s] || Time.zone, &)
    end
end
