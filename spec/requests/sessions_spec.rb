require "rails_helper"

RSpec.describe "Sessions" do
  let!(:user) { create(:user) }

  it "signs in with valid credentials" do
    sign_in_as(user)
    expect(response).to redirect_to(root_path)
    expect(user.sessions.count).to eq(1)
  end

  it "returns to the page requested before sign in" do
    get admin_users_path
    sign_in_as(create(:user, :admin))
    expect(response).to redirect_to(admin_users_url)
  end

  it "refuses a wrong password" do
    post session_path, params: { email_address: user.email_address, password: "nope nope nope" }
    expect(response).to redirect_to(new_session_path(email_address: user.email_address))
    expect(flash[:alert]).to eq(I18n.t("sessions.invalid"))
  end

  it "gives the same answer for an unknown email and a disabled user" do
    post session_path, params: { email_address: "ghost@example.com", password: "nope nope nope" }
    unknown = flash[:alert]
    disabled = create(:user, :disabled)
    sign_in_as(disabled)
    expect(flash[:alert]).to eq(unknown)
    expect(disabled.sessions).to be_empty
  end

  it "signs out" do
    sign_in_as(user)
    delete session_path
    expect(response).to redirect_to(new_session_path)
    expect(user.sessions).to be_empty
    get root_path
    expect(response).to redirect_to(new_session_path)
  end

  it "signs out a user disabled while signed in" do
    create(:user, :admin)
    sign_in_as(user)
    user.update_columns(disabled_at: Time.current)
    get root_path
    expect(response).to redirect_to(new_session_path)
    expect(user.sessions).to be_empty
  end

  it "rate limits sign in" do
    11.times { post session_path, params: { email_address: user.email_address, password: "nope nope nope" } }
    expect(flash[:alert]).to eq(I18n.t("sessions.rate_limited"))
  end
end
