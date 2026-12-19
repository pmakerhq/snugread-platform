require "rails_helper"

RSpec.describe "First run", type: :system do
  it "sets up the admin, invites a member who accepts" do # rubocop:disable RSpec/ExampleLength
    visit "/"
    expect(page).to have_current_path(setup_path)

    fill_in "Email address", with: "admin@example.com"
    fill_in "Password", with: "correct horse battery"
    fill_in "Confirm password", with: "correct horse battery"
    click_button "Create admin account"

    expect(page).to have_content("Signed in as admin@example.com")
    click_link "Admin"
    click_link "New user"
    fill_in "Email address", with: "member@example.com"
    click_button "Create user"

    invitation = find_field("Invitation link").value
    expect(invitation).to include("/invitations/")
    click_button "Sign out"

    visit invitation
    fill_in "Password", with: "a brand new password"
    fill_in "Confirm password", with: "a brand new password"
    click_button "Save password and sign in"

    expect(page).to have_content("Signed in as member@example.com")
    expect(page).to have_no_link("Admin")
    visit admin_users_path
    expect(page).to have_content("The page you were looking for doesn't exist")
  end
end
