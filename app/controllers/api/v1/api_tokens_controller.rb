module Api
  module V1
    class ApiTokensController < BaseController
      # The counter of the sign-ins: a stolen token gives no extra attempts at the password.
      rate_limit to: 10, within: 3.minutes, only: :create, scope: "sessions",
                 with: -> { render_error :too_many_requests, "rate_limited", I18n.t("api.errors.rate_limited") }

      def index
        @api_tokens = paginate(Current.user.api_tokens.order(created_at: :desc, id: :desc))
      end

      # A new password ends the sessions of the web, never the tokens. So a token alone cannot make another one, which would
      # still work once the first is revoked. bcrypt raises on a null byte, which no password can hold.
      def create
        name, password = params.expect(:name, :password)
        unless Current.user.authenticate(password.to_s.delete("\0"))
          message = I18n.t("api.errors.wrong_password")
          return unprocessable message, details: { password: [ message ] }
        end

        @api_token, @plaintext = ApiToken.generate(user: Current.user, name:)
        raise ActiveRecord::RecordInvalid, @api_token unless @api_token.persisted?

        response.headers["Cache-Control"] = "no-store"
        render :create, status: :created
      end

      def destroy
        Current.user.api_tokens.find(params[:id]).revoke!
        head :no_content
      end
    end
  end
end
