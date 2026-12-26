module Api
  module V1
    # Opens a temporary account on a demo server (Demo).
    class DemoSessionsController < BaseController
      include TokenIssuing

      skip_before_action :authenticate
      before_action -> { render_error :not_found, "demo_unavailable", I18n.t("api.errors.demo_unavailable") }, unless: -> { Demo.enabled? }
      before_action :require_setup
      # Same counter (scope) as the web form.
      rate_limit to: 10, within: 1.hour, scope: "demos", by: -> { Demo.visitor(request.remote_ip) },
                 with: -> { render_error :too_many_requests, "rate_limited", I18n.t("api.errors.rate_limited") }

      # An invalid token name leaves no account behind.
      def create
        User.transaction { issue_token Demo.start!, template: "api/v1/demo_sessions/create" }
      rescue Demo::Full
        render_error :service_unavailable, "demo_full", I18n.t("sessions.demo_full")
      end
    end
  end
end
