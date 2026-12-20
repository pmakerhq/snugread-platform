require "rails_helper"

RSpec.describe "Magic link sign-in" do
  let!(:user) { create(:user, email_address: "reader@example.com") }

  it "requests a link, then signs in from the confirmation page" do
    visit new_session_path
    click_link "Email me a sign-in link"
    expect(page).to have_current_path(new_magic_link_path)
    fill_in "Email address", with: user.email_address
    click_button "Email me a link"
    expect(page).to have_content("a sign-in link is on its way")

    visit magic_link_token_path(user.generate_token_for(:magic_link))
    expect(page).to have_no_button("account_menu_button")
    click_button "Sign in as reader@example.com"
    open_account_menu
    within("#account_menu") { expect(page).to have_content("reader@example.com") }
  end
end
