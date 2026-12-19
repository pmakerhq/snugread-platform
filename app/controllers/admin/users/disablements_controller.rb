module Admin
  module Users
    class DisablementsController < Admin::BaseController
      before_action :set_user

      def create
        if @user == Current.user
          redirect_to admin_users_path, alert: t(".self")
        elsif disable_user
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

        def disable_user
          @user.disable!
        rescue ActiveRecord::RecordInvalid
          false
        end
    end
  end
end
