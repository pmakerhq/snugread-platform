require "rails_helper"

RSpec.describe "Native sign-in" do
  let!(:user) { create(:user, email_address: "reader@example.com") }

  it "confirms the emailed link, then offers to open the app" do
    visit native_sign_in_path(NativeSignIn.new(user, "c" * 43).link_token)
    expect(page).to have_content("only if you asked for this link")
    expect(page).to have_content("reader@example.com")
    click_button "Sign in"

    expect(page).to have_content("Go back to the app")
    expect(find_link("Open SnugRead")[:href]).to start_with("snugread://sign-in?code=")
  end
end
