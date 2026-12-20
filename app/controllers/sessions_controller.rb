class SessionsController < ApplicationController
  allow_unauthenticated_access only: %i[ new create ]
  rate_limit to: 10, within: 3.minutes, only: :create, with: -> { redirect_to new_session_path, alert: t("sessions.rate_limited") }

  def new
  end

  def create
    user = User.authenticate_by(params.permit(:email_address, :password))

    if user&.active?
      start_new_session_for user
      # An admin who left the first-run wizard before it finished picks it up where it stopped.
      session[:return_to_after_authenticating] ||= setup_resume_path if user.admin? && (Library.none? || Library.in_setup.exists?)
      redirect_to after_authentication_url
    else
      redirect_to new_session_path(email_address: params[:email_address]), alert: t("sessions.invalid")
    end
  end

  def destroy
    terminate_session
    redirect_to new_session_path, status: :see_other
  end
end
