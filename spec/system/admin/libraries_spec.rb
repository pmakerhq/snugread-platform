require "rails_helper"

RSpec.describe "Admin libraries", :library_roots, type: :system do
  before do
    admin = create(:user, :admin)
    visit new_session_path
    fill_in "Email address", with: admin.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    page.has_button?("account_menu_button") # wait for the redirect
  end

  it "creates a managed and an external library through the form" do # rubocop:disable RSpec/ExampleLength
    visit admin_libraries_path
    expect(page).to have_content("No library yet")
    click_link "Create a library"

    fill_in "Name", with: "Novels"
    expect(page).to have_no_field("Folder path")
    click_button "Create library"
    expect(page).to have_content("Library created")
    expect(File.directory?(library_root.join("novels"))).to be(true)

    visit new_admin_library_path
    fill_in "Name", with: "Comics"
    choose "External"
    folder = external_root.join("comics").tap(&:mkpath)
    fill_in "Folder path", with: folder.to_s
    check "Allow SnugRead to change files in this folder"
    expect(page).to have_content("Originals are backed up first")
    click_button "Create library"
    expect(page).to have_content("Library created")
    expect(page).to have_content("Writable")
  end

  it "explains an external path outside the allowed roots" do
    visit new_admin_library_path
    fill_in "Name", with: "Bad"
    choose "External"
    fill_in "Folder path", with: roots_dir.to_s
    click_button "Create library"
    expect(page).to have_content("is outside the allowed folders")
  end
end
