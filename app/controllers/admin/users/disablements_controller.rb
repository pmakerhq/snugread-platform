module Admin
  module Users
    class DisablementsController < Admin::BaseController
      before_action :set_user

      def create
        if @user.disable(by: Current.user)
          redirect_to admin_users_path, notice: t(".disabled")
        else
          redirect_to admin_users_path, alert: @user.errors.full_messages.to_sentence
        end
      end

      def destroy
        @user.enable!
        redirect_to admin_users_path, notice: t(".enabled")
      end

      private
        def set_user
          @user = User.find(params[:user_id])
        end
    end
  end
end
