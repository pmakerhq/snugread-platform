require "rails_helper"

RSpec.describe "User onboarding" do
  let(:user) { create(:user, :not_onboarded) }

  before { sign_in_as user }

  it "sends a signed-in user who has not been onboarded to the welcome step" do
    follow_redirect!
    get root_path
    expect(response).to redirect_to(onboarding_path(:welcome))
    get new_library_upload_path(1)
    expect(response).to redirect_to(onboarding_path(:welcome))
  end

  it "does not intercept sign-out or the API" do
    delete session_path
    expect(response).to redirect_to(new_session_path)
    get "/api/v1/me"
    expect(response).to have_http_status(:unauthorized)
  end

  it "walks the steps and saves the preferences" do
    get onboarding_path(:welcome)
    expect(response.body).to include("Step 1 of 3")
    put onboarding_path(:welcome)
    expect(response).to redirect_to(onboarding_path(:preferences))
    put onboarding_path(:preferences), params: { user: { locale: "fr", theme: "sepia", font: "dyslexic" } }
    expect(response).to redirect_to(onboarding_path(:done))
    expect(user.reload).to have_attributes(locale: "fr", theme: "sepia", font: "dyslexic", onboarded_at: nil)
    expect(user.reader_settings).to eq("theme" => "sepia", "font" => "dyslexic")
    put onboarding_path(:done)
    expect(response).to redirect_to(root_path)
    expect(user.reload).to be_onboarded
    get root_path
    expect(response).to have_http_status(:ok)
  end

  it "re-renders invalid preferences" do
    put onboarding_path(:preferences), params: { user: { theme: "neon" } }
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "returns 404 for unknown or internal steps" do
    put onboarding_path("nope")
    expect(response).to have_http_status(:not_found)
    put onboarding_path("wicked_finish")
    expect(response).to have_http_status(:not_found)
  end

  it "can be skipped" do
    post skip_onboarding_path
    expect(response).to redirect_to(root_path)
    expect(user.reload).to be_onboarded
  end

  it "returns 404 once completed" do
    user.update!(onboarded_at: Time.current)
    get onboarding_path(:welcome)
    expect(response).to have_http_status(:not_found)
  end

  it "requires sign-in" do
    delete session_path
    get onboarding_path(:welcome)
    expect(response).to redirect_to(new_session_path)
  end
end
