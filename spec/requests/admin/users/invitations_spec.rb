require "rails_helper"

RSpec.describe "Admin user invitations" do
  let!(:admin) { create(:user, :admin) }
  let!(:invitee) { User.invite(email_address: "invitee@example.com", role: :member) }

  it "lets an admin email the invitation" do
    sign_in_as(admin)
    expect { post admin_user_invitation_path(invitee) }.to have_enqueued_mail(InvitationMailer, :invite)
    expect(response).to redirect_to(admin_users_path)
  end

  it "offers the button after creating a user" do
    sign_in_as(admin)
    post admin_users_path, params: { user: { email_address: "fresh@example.com", role: "member" } }
    follow_redirect!
    expect(response.body).to include(admin_user_invitation_path(User.find_by!(email_address: "fresh@example.com")))
  end

  it "is a 404 for members" do
    sign_in_as(create(:user))
    expect { post admin_user_invitation_path(invitee) }.not_to have_enqueued_mail
    expect(response).to have_http_status(:not_found)
  end

  it "is a 404 when mail is not configured" do
    allow(Snugread).to receive(:mail_configured?).and_return(false)
    sign_in_as(admin)
    post admin_user_invitation_path(invitee)
    expect(response).to have_http_status(:not_found)
  end
end
