require "rails_helper"

RSpec.describe "Problem files", :library_roots, type: :system do
  it "shows a corrupted file with a readable reason and queues a retry" do
    library = create(:library)
    create(:book, library: library, status: "failed", relative_path: "novels/broken.epub", error_message: "Zip::Error: truncated archive", analyzed_at: 2.hours.ago)
    admin = create(:user, :admin)
    visit new_session_path
    fill_in "Email address", with: admin.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    page.has_button?("account_menu_button")

    visit problem_files_path
    expect(page).to have_content("Could not read this file").and have_content("novels/broken.epub")
    expect(page).to have_content("2 hours ago")
    find("button[aria-label='Retry novels/broken.epub']").click

    expect(page).to have_content("Queued")
    expect(page).to have_no_css("button[aria-label='Retry novels/broken.epub']")
  end
end
