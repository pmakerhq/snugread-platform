class InvitationMailer < ApplicationMailer
  def invite(user)
    @user = user
    @url = invitation_url(user.generate_token_for(:invitation))
    I18n.with_locale(user.locale || I18n.default_locale) do
      mail subject: t(".subject"), to: user.email_address
    end
  end
end
