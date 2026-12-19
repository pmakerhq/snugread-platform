class PasswordsController < ApplicationController
  allow_unauthenticated_access
  before_action :require_mail, only: %i[ new create ]
  before_action :set_user_by_token, only: %i[ edit update ]
  rate_limit to: 10, within: 3.minutes, only: :create, with: -> { redirect_to new_password_path, alert: t("passwords.rate_limited") }

  def new
  end

  def create
    user = User.active.find_by(email_address: params[:email_address])
    PasswordsMailer.reset(user).deliver_later if user

    redirect_to new_session_path, notice: t("passwords.sent")
  end

  def edit
  end

  def update
    if @user.update(params.permit(:password, :password_confirmation))
      @user.sessions.destroy_all
      redirect_to new_session_path, notice: t("passwords.reset")
    else
      redirect_to edit_password_path(params[:token]), alert: @user.errors.full_messages.to_sentence
    end
  end

  private
    def require_mail
      render_not_found unless Snugread.mail_configured?
    end

    def set_user_by_token
      @user = User.find_by_password_reset_token!(params[:token])
      raise ActiveSupport::MessageVerifier::InvalidSignature if @user.disabled?
    rescue ActiveSupport::MessageVerifier::InvalidSignature
      redirect_to new_password_path, alert: t("passwords.invalid_token")
    end
end
