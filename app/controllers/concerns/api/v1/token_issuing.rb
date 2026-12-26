module Api
  module V1
    # Sign-in endpoints: open to clients without a token, they answer with a new one.
    module TokenIssuing
      private
        # Same case as ApplicationController#require_setup, where the browser goes to the first-run wizard.
        def require_setup
          render_error :conflict, "setup_required", I18n.t("api.errors.setup_required") if User.none?
        end

        # The plaintext is only ever in this response.
        def issue_token(user, template: "api/v1/sessions/create")
          api_token, plaintext = ApiToken.generate(user: user, name: params.expect(:name))
          raise ActiveRecord::RecordInvalid, api_token unless api_token.persisted?

          response.headers["Cache-Control"] = "no-store"
          render template, status: :created, locals: { api_token: api_token, plaintext: plaintext }
        end
    end
  end
end
