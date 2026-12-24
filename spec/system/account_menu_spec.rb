require "rails_helper"

RSpec.describe "Account menu", :library_roots, type: :system do
  def sign_in(user)
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    find_button("account_menu_button")
  end

  def focused_item
    find("#account_menu [role='menuitem']:focus")
  end

  context "with an admin" do
    before do
      create(:library)
      sign_in(create(:user, :admin))
    end

    it "opens with Arrow Down on the focused first item and moves with the arrow keys" do
      expect(page).to have_no_content("Signed in as")
      find_button("account_menu_button").send_keys(:down)

      expect(page).to have_css("#account_menu_button[aria-expanded='true']")
      expect(page).to have_css("#account_menu", text: "Administration")
      expect(focused_item).to have_text("Upload books")
      focused_item.send_keys(:down)
      expect(focused_item).to have_text("Highlights")
      focused_item.send_keys(:end)
      expect(focused_item).to have_text("Sign out")
    end

    it "closes with Escape, returns focus to the button, then navigates" do
      open_account_menu
      focused_item.send_keys(:escape)
      expect(page).to have_no_css("#account_menu:popover-open")
      expect(page).to have_css("#account_menu_button[aria-expanded='false']:focus")

      open_account_menu
      within("#account_menu") { click_link "Statistics" }
      expect(page).to have_current_path(stats_path)
    end
  end

  it "shows the email inside and no admin links for a member" do
    user = create(:user)
    sign_in(user)
    open_account_menu
    within("#account_menu") do
      expect(page).to have_content(user.email_address)
      expect(page).to have_link("Account")
      expect(page).to have_no_content("Administration")
      expect(page).to have_no_link("Manage libraries")
    end
  end
end
