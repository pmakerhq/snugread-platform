module Admin
  module Users
    class InvitationsController < BaseController
      before_action :require_mail

      def create
        user = User.active.find(params[:user_id])
        InvitationMailer.invite(user).deliver_later
        redirect_to admin_users_path, notice: t(".sent", email: user.email_address)
      end

      private
        def require_mail
          render_not_found unless Snugread.mail_configured?
        end
    end
  end
end
