require "rails_helper"

RSpec.describe "Library rescan", :library_roots, type: :system do
  let!(:admin) { create(:user, :admin) }
  let!(:library) { create(:library, name: "Novels") }

  before do
    visit new_session_path
    fill_in "Email address", with: admin.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    page.has_button?("account_menu_button") # wait for the redirect
  end

  it "queues a scan from the library page" do
    visit admin_library_path(library)
    click_button "Rescan"
    expect(page).to have_content("Scan queued")
  end

  it "queues a scan from the library index" do
    visit admin_libraries_path
    within("tr", text: "Novels") { click_button "Rescan" }
    expect(page).to have_content("Scan queued")
  end
end
