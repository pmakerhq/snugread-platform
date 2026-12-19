class SetupsController < ApplicationController
  allow_unauthenticated_access
  skip_before_action :require_setup
  before_action :ensure_fresh_instance
  rate_limit to: 10, within: 3.minutes, only: :create, with: -> { redirect_to setup_path, alert: t("setups.rate_limited") }

  def new
    @user = User.new
  end

  def create
    @user = User.create_first_admin!(user_params)
    start_new_session_for @user
    redirect_to root_path, notice: t(".created")
  rescue User::AlreadySetUp
    redirect_to new_session_path
  rescue ActiveRecord::RecordInvalid => error
    @user = error.record
    render :new, status: :unprocessable_entity
  end

  private
    # Once a user exists, the page does not exist.
    def ensure_fresh_instance
      render_not_found if User.exists? && action_name == "new"
    end

    def user_params
      params.expect(user: %i[ email_address password password_confirmation ])
    end
end
