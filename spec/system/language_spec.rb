require "rails_helper"

RSpec.describe "Language", type: :system do
  it "switches the interface to French from the account page" do
    user = create(:user)
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"

    open_account_menu
    click_link "Account"
    select "Français", from: "Language"
    click_button "Save"

    expect(page).to have_css("html[lang=fr]")
    expect(page).to have_content("Compte mis à jour")
    open_account_menu
    expect(page).to have_button("Se déconnecter")
  end
end
