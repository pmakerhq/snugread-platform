require "rails_helper"

RSpec.describe "User onboarding", type: :system do
  let!(:user) { create(:user, :not_onboarded) }

  def sign_in
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
  end

  it "walks welcome, preferences and done once" do
    sign_in
    expect(page).to have_content("Welcome to SnugRead")
    expect(page).to have_content("Step 1 of 3")
    click_button "Continue"

    choose "Sepia"
    choose "Sans serif"
    click_button "Continue"

    expect(page).to have_content("You are all set")
    click_button "Start reading"
    open_account_menu
    within("#account_menu") { expect(page).to have_content(user.email_address) }
    expect(user.reload).to have_attributes(theme: "sepia", font: "sans_serif")
    visit onboarding_path(:welcome)
    expect(page).to have_content("Page not found")
  end

  it "can be skipped from any step" do
    sign_in
    click_button "Continue"
    click_button "Skip"
    open_account_menu
    within("#account_menu") { expect(page).to have_content(user.email_address) }
    expect(user.reload).to be_onboarded
  end
end
