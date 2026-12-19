require "rails_helper"

RSpec.describe "Invitations" do
  let(:invited) { User.invite(email_address: "new@example.com", role: "member") }
  let(:token) { invited.generate_token_for(:invitation) }
  let(:params) { { user: { password: "a brand new password", password_confirmation: "a brand new password" } } }

  it "shows the form for a valid token" do
    get invitation_path(token)
    expect(response).to have_http_status(:ok)
  end

  it "sets the password and signs the invitee in" do
    patch invitation_path(token), params: params
    expect(response).to redirect_to(root_path)
    expect(invited.reload.authenticate("a brand new password")).to be_truthy
    expect(invited.sessions.count).to eq(1)
  end

  it "re-renders on mismatched passwords" do
    params[:user][:password_confirmation] = "different"
    patch invitation_path(token), params: params
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "cannot be reused" do
    token
    patch invitation_path(token), params: params
    delete session_path
    get invitation_path(token)
    expect(response).to redirect_to(new_session_path)
  end

  it "rejects an expired token" do
    token
    travel 8.days do
      get invitation_path(token)
      expect(response).to redirect_to(new_session_path)
    end
  end

  it "rejects a disabled user" do
    create(:user, :admin)
    token
    invited.disable!
    patch invitation_path(token), params: params
    expect(response).to redirect_to(new_session_path)
    expect(invited.sessions).to be_empty
  end
end
