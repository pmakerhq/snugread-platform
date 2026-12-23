module Api
  module V1
    module Admin
      module Users
        class DisablementsController < Admin::BaseController
          before_action :set_user

          def create
            raise ActiveRecord::RecordInvalid, @user unless @user.disable(by: Current.user)

            render "api/v1/admin/users/show"
          end

          def destroy
            @user.enable!
            render "api/v1/admin/users/show"
          end

          private
            def set_user
              @user = User.find(params[:user_id])
            end
        end
      end
    end
  end
end
