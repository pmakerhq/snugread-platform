module Api
  module V1
    # Magic link sign-in for native clients, see NativeSignIn.
    class MagicLinksController < BaseController
      include TokenIssuing

      TOO_MANY = -> { render_error :too_many_requests, "rate_limited", "Too many requests" }

      skip_before_action :authenticate
      # Same limits and same counters (scope and name) as the web form.
      rate_limit to: 5, within: 15.minutes, only: :create, scope: "magic_links", name: "ip", with: TOO_MANY
      rate_limit to: 3, within: 15.minutes, only: :create, scope: "magic_links", name: "email",
                 by: -> { params[:email_address].to_s.strip.downcase }, with: TOO_MANY
      rate_limit to: 10, within: 3.minutes, only: :exchange, name: "exchange", with: TOO_MANY
      before_action :require_setup
      before_action :require_mail, only: :create

      # Same response whether or not the account exists; the email only goes out for active users.
      def create
        email_address, code_challenge = params.expect(:email_address, :code_challenge)
        return invalid_challenge unless code_challenge.to_s.match?(NativeSignIn::CHALLENGE_FORMAT)

        user = User.active.find_by(email_address: email_address.to_s)
        MagicLinkMailer.sign_in_link(user, code_challenge: code_challenge).deliver_later if user
        head :accepted
      end

      def exchange
        code, code_verifier, = params.expect(:code, :code_verifier, :name)
        sign_in = NativeSignIn.find_by_code(code.to_s)
        return invalid_code unless sign_in&.verified_by?(code_verifier.to_s)

        # An invalid token name rolls the consumption back, so the client can try again.
        User.transaction do
          sign_in.user.consume_magic_link ? issue_token(sign_in.user) : invalid_code
        end
      end

      private
        def require_mail
          render_error :not_found, "magic_link_unavailable", "This server does not send email" unless Snugread.mail_configured?
        end

        def invalid_challenge
          render_error :unprocessable_content, "unprocessable", "Invalid code challenge",
            details: { code_challenge: [ "must be the unpadded base64url SHA-256 of the verifier" ] }
        end

        def invalid_code
          unauthorized "invalid_code", "Invalid, expired or already used code"
        end
    end
  end
end
