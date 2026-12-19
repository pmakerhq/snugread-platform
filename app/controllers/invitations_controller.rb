class InvitationsController < ApplicationController
  allow_unauthenticated_access
  before_action :set_user

  def edit
  end

  def update
    if @user.update(params.expect(user: %i[ password password_confirmation ]))
      start_new_session_for @user
      redirect_to root_path, notice: t(".accepted")
    else
      render :edit, status: :unprocessable_entity
    end
  end

  private
    def set_user
      @user = User.find_by_invitation_token(params[:token])
      redirect_to new_session_path, alert: t("invitations.invalid") unless @user
    end
end
