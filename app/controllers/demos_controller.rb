# "Try the demo" on the sign-in page (Demo).
class DemosController < ApplicationController
  allow_unauthenticated_access
  before_action -> { render_not_found unless Demo.enabled? }
  # Same counter (scope) as the API.
  rate_limit to: 10, within: 1.hour, scope: "demos", by: -> { Demo.visitor(request.remote_ip) },
             with: -> { redirect_to new_session_path, alert: t("sessions.rate_limited") }

  def create
    start_new_session_for Demo.start!
    redirect_to root_path
  rescue Demo::Full
    redirect_to new_session_path, alert: t("sessions.demo_full")
  end
end
