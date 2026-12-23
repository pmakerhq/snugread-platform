module Api
  module V1
    module Admin
      class UsersController < BaseController
        before_action :set_user, only: %i[ show update ]

        def index
          @users = paginate(User.order(:email_address, :id))
        end

        def show
        end

        # The invitation link is only ever in this response: it lets its holder choose the password.
        def create
          @user = User.invite(email_address: params[:email_address].to_s, role: params[:role].to_s)
          raise ActiveRecord::RecordInvalid, @user unless @user.persisted?

          @invitation_url = invitation_url(@user.generate_token_for(:invitation))
          response.headers["Cache-Control"] = "no-store"
          render status: :created
        end

        def update
          @user.update!(role: params[:role].to_s) unless params[:role].nil?
          render :show
        end

        private
          def set_user
            @user = User.find(params[:id])
          end
      end
    end
  end
end
