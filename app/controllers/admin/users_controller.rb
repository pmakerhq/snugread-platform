module Admin
  class UsersController < BaseController
    before_action :set_user, only: %i[ edit update ]

    def index
      @users = User.order(:email_address)
    end

    def new
      @user = User.new
    end

    def create
      @user = User.invite(**invite_params)
      if @user.persisted?
        flash[:invitation] = { "id" => @user.id, "email" => @user.email_address, "url" => invitation_url(@user.generate_token_for(:invitation)) }
        redirect_to admin_users_path
      else
        render :new, status: :unprocessable_entity
      end
    end

    def edit
    end

    def update
      if @user.update(params.expect(user: %i[ role ]))
        redirect_to admin_users_path, notice: t(".updated")
      else
        render :edit, status: :unprocessable_entity
      end
    end

    private
      def set_user
        @user = User.find(params[:id])
      end

      def invite_params
        params.expect(user: %i[ email_address role ]).to_h.symbolize_keys
      end
  end
end
