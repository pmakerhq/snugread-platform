class MagicLinkMailer < ApplicationMailer
  def sign_in_link(user)
    @user = user
    @url = magic_link_token_url(user.generate_token_for(:magic_link))
    @duration = User::MAGIC_LINK_EXPIRY
    I18n.with_locale(user.locale || I18n.default_locale) do
      mail subject: t(".subject"), to: user.email_address
    end
  end
end
