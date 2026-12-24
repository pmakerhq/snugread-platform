module Api
  module V1
    # One audio file of an audiobook, with Range support. A player asks for many small ranges.
    class AudiobookTracksController < BaseController
      self.default_rate_limit = false
      api_rate_limit to: 1200

      include AudiobookReading

      before_action :set_audiobook

      def show
        send_track || render_error(:not_found, "not_found", I18n.t("api.errors.file_unavailable"))
      end
    end
  end
end
