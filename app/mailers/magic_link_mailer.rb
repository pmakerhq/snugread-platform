class MagicLinkMailer < ApplicationMailer
  # With a code challenge the link ends in the native client that sent it, otherwise in the browser.
  def sign_in_link(user, code_challenge: nil)
    @user = user
    @url = code_challenge ? native_sign_in_url(NativeSignIn.new(user, code_challenge).link_token) : magic_link_token_url(user.generate_token_for(:magic_link))
    @duration = User::MAGIC_LINK_EXPIRY
    I18n.with_locale(user.locale || I18n.default_locale) do
      mail subject: t(".subject"), to: user.email_address
    end
  end
end
