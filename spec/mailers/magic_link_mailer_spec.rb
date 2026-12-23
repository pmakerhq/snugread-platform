require "rails_helper"

RSpec.describe MagicLinkMailer do
  it "sends a link valid for 15 minutes to the user" do
    user = create(:user)
    mail = described_class.sign_in_link(user)
    expect(mail.to).to eq([ user.email_address ])
    expect(mail.subject).to eq("Your SnugRead sign-in link")
    link = mail.text_part.body.to_s[%r{http://example\.com/magic_link/\S+}]
    expect(User.find_by_magic_link_token(link.split("/").last)).to eq(user)
    expect(mail.html_part.body.to_s).to include("15 minutes")
  end

  it "links to the native confirmation page when a client sent a challenge" do
    user = create(:user)
    mail = described_class.sign_in_link(user, code_challenge: "c" * 43)
    token = mail.text_part.body.to_s[%r{http://example\.com/native_sign_in/(\S+)}, 1]
    expect(NativeSignIn.find_by_link_token(token)).to have_attributes(user: user, code_challenge: "c" * 43)
    expect(mail.text_part.body.to_s).not_to include("/magic_link/")
  end

  it "renders in the recipient's locale" do
    mail = described_class.sign_in_link(create(:user, locale: "fr"))
    expect(mail.subject).to eq("Votre lien de connexion SnugRead")
    expect(mail.text_part.body.to_s).to include("Connectez-vous")
  end
end
