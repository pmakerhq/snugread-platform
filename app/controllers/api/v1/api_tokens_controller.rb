module Api
  module V1
    class ApiTokensController < BaseController
      def index
        @api_tokens = paginate(Current.user.api_tokens.order(created_at: :desc, id: :desc))
      end

      def destroy
        Current.user.api_tokens.find(params[:id]).revoke!
        head :no_content
      end
    end
  end
end
