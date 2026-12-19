require "rails_helper"

RSpec.describe InvitationMailer do
  let(:user) { User.invite(email_address: "invitee@example.com", role: :member) }

  it "links to the invitation page" do
    mail = described_class.invite(user)
    expect(mail.to).to eq([ "invitee@example.com" ])
    expect(mail.subject).to eq("You are invited to SnugRead")
    expect(mail.text_part.body.to_s).to match(%r{http://example\.com/invitations/\S+})
  end

  it "renders in the recipient's locale" do
    user.update!(locale: "fr")
    expect(described_class.invite(user).subject).to eq("Vous êtes invité sur SnugRead")
  end
end
