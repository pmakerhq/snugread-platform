module Api
  module V1
    module Admin
      module Users
        # A new invitation link, for a user whose link expired. Never for someone who already uses the account: the link
        # sets a password.
        class InvitationLinksController < Admin::BaseController
          def create
            @user = User.active.find(params[:user_id])
            return render_error :conflict, "already_joined", I18n.t("api.errors.already_joined") unless @user.invitation_pending?

            @invitation_url = invitation_url(@user.generate_token_for(:invitation))
            response.headers["Cache-Control"] = "no-store"
            render "api/v1/admin/users/create", status: :created
          end
        end
      end
    end
  end
end
