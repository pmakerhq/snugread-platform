require "rails_helper"

RSpec.describe "API tokens", type: :system do
  let!(:user) { create(:user) }

  it "creates a token shown once, then revokes it" do # rubocop:disable RSpec/ExampleLength
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"

    open_account_menu
    click_link "API tokens"
    expect(page).to have_content("No tokens yet")
    fill_in "Name", with: "Backup script"
    click_button "Create token"

    expect(page).to have_content("It will not be shown again")
    expect(find_field("Token").value).to start_with("snugread_")
    expect(page).to have_content("Active")

    visit account_api_tokens_path
    expect(page).to have_no_field("Token")
    accept_confirm { click_button "Revoke" }
    expect(page).to have_content("Revoked")
    expect(page).to have_no_button("Revoke")
  end
end
