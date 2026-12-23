module Api
  module V1
    class SessionsController < BaseController
      include TokenIssuing

      skip_before_action :authenticate, only: :create
      # Same limit and same counter (scope) as the web form, so the API gives no extra attempts.
      rate_limit to: 10, within: 3.minutes, only: :create, scope: "sessions",
                 with: -> { render_error :too_many_requests, "rate_limited", I18n.t("api.errors.rate_limited") }
      before_action :require_setup, only: :create

      def create
        email_address, password, = params.expect(:email_address, :password, :name)
        # bcrypt raises on a null byte, which no password can hold.
        user = User.authenticate_by(email_address: email_address.to_s, password: password.to_s.delete("\0"))

        if user&.active?
          issue_token user
        else
          unauthorized "invalid_credentials", I18n.t("api.errors.invalid_credentials")
        end
      end

      def destroy
        Current.api_token.revoke!
        head :no_content
      end
    end
  end
end
