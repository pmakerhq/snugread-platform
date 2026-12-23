require "rails_helper"

RSpec.describe "Native sign-ins" do
  let!(:user) { create(:user) }
  let(:sign_in) { NativeSignIn.new(user, "c" * 43) }
  let(:token) { sign_in.link_token }

  def code_in(response) = Rack::Utils.unescape(response.body[%r{href="snugread://sign-in\?code=([^"]+)"}, 1].to_s)

  it "never uses up the link on GET or HEAD" do
    get native_sign_in_path(token)
    expect(response).to have_http_status(:ok)
    expect(response.body).to include(user.email_address)
    expect(response.body).not_to include("snugread://")
    head native_sign_in_path(token)
    expect(user.reload.magic_link_consumed_at).to be_nil
  end

  it "hands a code to the app on POST, once, without signing in the browser" do
    post native_sign_in_path(token)
    expect(response).to have_http_status(:ok)
    expect(response.headers["Cache-Control"]).to eq("no-store")
    expect(NativeSignIn.find_by_code(code_in(response))).to have_attributes(user: user, code_challenge: "c" * 43)
    expect(user.sessions).to be_empty

    post native_sign_in_path(token)
    expect(response).to have_http_status(:gone)
    expect(response.body).not_to include("snugread://")
  end

  it "answers 410 for an unknown, expired or disabled user's link" do
    get native_sign_in_path("nope")
    expect(response).to have_http_status(:gone)
    token
    travel(16.minutes) { get native_sign_in_path(token) }
    expect(response).to have_http_status(:gone)
    user.update!(disabled_at: Time.current)
    post native_sign_in_path(token)
    expect(response).to have_http_status(:gone)
  end

  it "stays reachable in a browser signed in as a user who has not seen the welcome steps" do
    user.update!(onboarded_at: nil)
    sign_in_as(user)
    get native_sign_in_path(token)
    expect(response).to have_http_status(:ok)
  end

  it "returns 404 when mail is not configured" do
    allow(Snugread).to receive(:mail_configured?).and_return(false)
    get native_sign_in_path(token)
    expect(response).to have_http_status(:not_found)
    post native_sign_in_path(token)
    expect(response).to have_http_status(:not_found)
  end
end
