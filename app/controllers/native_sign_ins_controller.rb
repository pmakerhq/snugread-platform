# Confirmation page behind the link emailed to a native client. It never signs in the browser itself.
class NativeSignInsController < ApplicationController
  allow_unauthenticated_access
  skip_before_action :require_onboarding
  before_action :require_mail
  before_action :set_sign_in

  # Only shows the button: mail scanners prefetch GET links, so GET must never consume the token.
  def show
  end

  def update
    code = @sign_in.confirm
    return render_gone unless code

    response.headers["Cache-Control"] = "no-store"
    @app_url = "#{NativeSignIn::REDIRECT_URI}?#{{ code: code }.to_query}"
  end

  private
    def require_mail
      render_not_found unless Snugread.mail_configured?
    end

    def set_sign_in
      @sign_in = NativeSignIn.find_by_link_token(params[:token])
      render_gone unless @sign_in
    end

    def render_gone
      @sign_in = nil
      render :show, status: :gone
    end
end
