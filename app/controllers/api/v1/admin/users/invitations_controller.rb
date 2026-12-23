module Api
  module V1
    module Admin
      module Users
        class InvitationsController < Admin::BaseController
          before_action :require_mail

          def create
            InvitationMailer.invite(User.active.find(params[:user_id])).deliver_later
            head :accepted
          end

          private
            def require_mail
              render_error :not_found, "mail_unavailable", I18n.t("api.errors.mail_unavailable") unless Snugread.mail_configured?
            end
        end
      end
    end
  end
end
