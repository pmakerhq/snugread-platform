module Account
  class ApiTokensController < ApplicationController
    def index
      @api_token = ApiToken.new
      load_tokens
    end

    # Renders the plaintext in the response: it is never redirected, flashed or stored.
    def create
      @api_token, @plaintext = ApiToken.generate(user: Current.user, name: params.expect(api_token: [ :name ])[:name])
      if @api_token.persisted?
        response.headers["Cache-Control"] = "no-store"
        @created_name = @api_token.name
        @api_token = ApiToken.new
        load_tokens
        render :index, status: :created
      else
        load_tokens
        render :index, status: :unprocessable_entity
      end
    end

    def destroy
      Current.user.api_tokens.find(params[:id]).revoke!
      redirect_to account_api_tokens_path, notice: t(".revoked")
    end

    private
      def load_tokens
        @api_tokens = Current.user.api_tokens.order(created_at: :desc, id: :desc)
      end
  end
end
