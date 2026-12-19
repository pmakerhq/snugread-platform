class MagicLinksController < ApplicationController
  allow_unauthenticated_access
  before_action :require_mail
  before_action :set_user, only: %i[ show update ]
  rate_limit to: 5, within: 15.minutes, only: :create, name: "ip", with: -> { render :create, status: :too_many_requests }
  rate_limit to: 3, within: 15.minutes, only: :create, name: "email", by: -> { params[:email_address].to_s.strip.downcase },
             with: -> { render :create, status: :too_many_requests }

  def new
  end

  # Same response whether or not the account exists; the email only goes out for active users.
  def create
    user = User.active.find_by(email_address: params[:email_address])
    MagicLinkMailer.sign_in_link(user).deliver_later if user
  end

  # Only shows the button: mail scanners prefetch GET links, so GET must never consume the token.
  def show
  end

  def update
    if @user.consume_magic_link
      start_new_session_for @user
      redirect_to after_authentication_url
    else
      @user = nil
      render :show, status: :gone
    end
  end

  private
    def require_mail
      render_not_found unless Snugread.mail_configured?
    end

    def set_user
      @user = User.find_by_magic_link_token(params[:token])
      render :show, status: :gone unless @user
    end
end
