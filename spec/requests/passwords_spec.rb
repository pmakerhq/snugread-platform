require "rails_helper"

RSpec.describe "Passwords" do
  let!(:user) { create(:user) }

  it "emails reset instructions to an active user" do
    expect { post passwords_path, params: { email_address: user.email_address } }.to have_enqueued_mail(PasswordsMailer, :reset)
    expect(response).to redirect_to(new_session_path)
  end

  it "sends nothing to unknown or disabled users but answers the same" do
    post passwords_path, params: { email_address: "ghost@example.com" }
    unknown = flash[:notice]
    disabled = create(:user, :disabled)
    expect { post passwords_path, params: { email_address: disabled.email_address } }.not_to have_enqueued_mail
    expect(flash[:notice]).to eq(unknown)
  end

  it "resets the password and drops sessions" do
    create(:session, user: user)
    put password_path(user.password_reset_token), params: { password: "another long password", password_confirmation: "another long password" }
    expect(response).to redirect_to(new_session_path)
    expect(user.reload.authenticate("another long password")).to be_truthy
    expect(user.sessions).to be_empty
  end

  it "rejects the reset link of a disabled user" do
    token = user.password_reset_token
    create(:user, :admin)
    user.disable!
    get edit_password_path(token)
    expect(response).to redirect_to(new_password_path)
  end
end
