require "rails_helper"

RSpec.describe "KOReader sync", type: :system do
  let!(:user) { create(:user) }

  it "is set up from the account page, connects, then turns off" do # rubocop:disable RSpec/ExampleLength
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    open_account_menu
    click_link "Account"
    click_link "Set up KOReader"

    click_button "Create the password"
    expect(page).to have_css("#password:focus", text: "It is shown only this once")
    password = find_by_id("password").first("dd").text.delete(" ")
    expect(password).to match(/\A[a-z]{16}\z/)

    # What the device does, over HTTP.
    key = OpenSSL::Digest::MD5.hexdigest(password)
    answer = Net::HTTP.get_response(URI("#{page.server_url}/koreader/users/auth"), { "x-auth-user" => user.email_address, "x-auth-key" => key })
    expect(answer.code).to eq("200")

    visit account_koreader_path
    expect(page).to have_content("Connected").and have_no_css("#password")
    accept_confirm { click_button "Turn off" }
    expect(page).to have_content("KOReader sync turned off").and have_button("Create the password")
  end
end
