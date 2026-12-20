require "rails_helper"

RSpec.describe "First run", :library_roots, type: :system do
  let(:dir) { Pathname(Dir.mktmpdir("snugread-setup")) }

  before { sample_books.epub(dir.join("first.epub"), title: "First Light", author: "Jane Doe") }

  after { FileUtils.rm_rf(dir) }

  it "walks the setup wizard with a managed library and an uploaded book, then invites a member" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
    visit "/"
    expect(page).to have_current_path(setup_path(:welcome))
    expect(page).to have_content("Step 1 of 5")
    expect(page).to have_css("[aria-current='step']", text: "Welcome")
    click_button "Continue"

    fill_in "Email address", with: "admin@example.com"
    fill_in "Password", with: "correct horse battery"
    fill_in "Confirm password", with: "correct horse battery"
    click_button "Create account"

    expect(page).to have_content("Step 3 of 5")
    fill_in "Name", with: "Novels"
    choose "Managed"
    click_button "Create library"

    expect(page).to have_content("Step 4 of 5")
    attach_file "files[]", dir.join("first.epub").to_s, make_visible: true
    expect(page).to have_css(".sr-upload--done")
    click_button "Continue"

    expect(page).to have_content("Ready to read")
    expect(page).to have_content("Novels")
    click_button "Open my library"
    expect(page).to have_css("h1", text: "Novels")
    visit setup_path(:welcome)
    expect(page).to have_content("Page not found")

    visit admin_users_path
    click_link "New user"
    fill_in "Email address", with: "member@example.com"
    click_button "Create user"

    invitation = find_field("Invitation link").value
    click_button "Sign out"

    visit invitation
    fill_in "Password", with: "a brand new password"
    fill_in "Confirm password", with: "a brand new password"
    click_button "Save password and sign in"

    expect(page).to have_content("Welcome to SnugRead")
    click_button "Skip"
    expect(page).to have_content("Signed in as member@example.com")
    expect(page).to have_no_link("Admin")
  end

  it "resumes the wizard at the exact step after signing out mid-way, and stays closed to others once finished" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
    visit "/"
    click_button "Continue"
    fill_in "Email address", with: "admin@example.com"
    fill_in "Password", with: "correct horse battery"
    fill_in "Confirm password", with: "correct horse battery"
    click_button "Create account"
    expect(page).to have_content("Step 3 of 5")

    visit root_path
    click_button "Sign out"
    visit setup_path(:library)
    expect(page).to have_content("Page not found")

    visit new_session_path
    fill_in "Email address", with: "admin@example.com"
    fill_in "Password", with: "correct horse battery"
    click_button "Sign in"
    expect(page).to have_current_path(setup_path(:library))
    expect(page).to have_content("Step 3 of 5")

    fill_in "Name", with: "Novels"
    choose "Managed"
    click_button "Create library"
    expect(page).to have_content("Step 4 of 5")

    visit root_path
    click_button "Sign out"
    visit new_session_path
    fill_in "Email address", with: "admin@example.com"
    fill_in "Password", with: "correct horse battery"
    click_button "Sign in"
    expect(page).to have_current_path(setup_path(:import))
    click_button "Continue"
    expect(page).to have_content("Step 5 of 5")

    visit root_path
    click_button "Sign out"
    visit new_session_path
    fill_in "Email address", with: "admin@example.com"
    fill_in "Password", with: "correct horse battery"
    click_button "Sign in"
    expect(page).to have_current_path(setup_path(:done))
    expect(page).to have_content("Step 5 of 5")
    click_button "Open my library"
    expect(page).to have_css("h1", text: "Novels")

    click_button "Sign out"
    visit setup_path(:admin_account)
    expect(page).to have_content("Page not found")
  end

  it "shows the scan of an external library and lets the user continue" do # rubocop:disable RSpec/ExampleLength
    external_root.join("shelf").mkpath
    sample_books.epub(external_root.join("shelf/first.epub"), title: "First Light", author: "Jane Doe")
    FileUtils.touch(external_root.join("shelf/first.epub"), mtime: 1.minute.ago.to_time)

    visit setup_path(:welcome)
    click_button "Continue"
    fill_in "Email address", with: "admin@example.com"
    fill_in "Password", with: "correct horse battery"
    fill_in "Confirm password", with: "correct horse battery"
    click_button "Create account"

    fill_in "Name", with: "Shelf"
    choose "External"
    fill_in "Folder path", with: external_root.join("shelf").to_s
    click_button "Create library"

    expect(page).to have_content("Bring in your books")
    expect(page).to have_content("Import status")
    click_button "Continue"
    expect(page).to have_content("Ready to read")
  end
end
