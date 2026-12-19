require "rails_helper"

RSpec.describe PasswordsMailer do
  it "uses the default locale when the user has none" do
    expect(described_class.reset(create(:user)).subject).to eq("Reset your password")
  end

  it "renders in the recipient's locale" do
    mail = described_class.reset(create(:user, locale: "fr"))
    expect(mail.subject).to eq("Réinitialisez votre mot de passe")
    expect(mail.text_part.body.to_s).to include("Vous pouvez réinitialiser")
  end
end
