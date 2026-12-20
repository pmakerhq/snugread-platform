require "rails_helper"

RSpec.describe "Phone navigation menu", type: :system do
  before do
    user = create(:user)
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    find_button("account_menu_button") # signed in: wait before resizing
    page.current_window.resize_to(390, 844)
  end

  it "opens the navigation in a sheet, navigates and closes with Escape" do
    visit stats_path
    menu_button = find_button("Open menu")
    expect(page).to have_no_link("Series")
    expect(menu_button["aria-expanded"]).to eq("false")

    menu_button.click
    within("dialog#app_menu") { expect(page).to have_link("Series") }
    expect(menu_button["aria-expanded"]).to eq("true")

    find("dialog#app_menu").send_keys(:escape)
    expect(page).to have_no_css("dialog#app_menu[open]")
    expect(page).to have_css("button[aria-label='Open menu'][aria-expanded='false']:focus")

    find_button("Open menu").click
    within("dialog#app_menu") { click_link "Series" }
    expect(page).to have_current_path(series_index_path)
    expect(page).to have_no_css("dialog#app_menu[open]")
  end
end
