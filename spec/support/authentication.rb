module AuthenticationHelpers
  PASSWORD = "correct horse battery".freeze

  def sign_in_as(user)
    post session_path, params: { email_address: user.email_address, password: PASSWORD }
  end
end

RSpec.configure do |config|
  config.include AuthenticationHelpers, type: :request
end

# From lg the account and admin links sit in the header account menu.
module AccountMenuHelpers
  def open_account_menu
    find_button("account_menu_button").click
    find("#account_menu", visible: true)
  end

  def sign_out
    open_account_menu
    click_button "Sign out"
    expect(page).to have_button("Sign in")
  end
end

RSpec.configure do |config|
  config.include AccountMenuHelpers, type: :system
end

RSpec.configure do |config|
  config.include ActiveSupport::Testing::TimeHelpers
end

RSpec.configure do |config|
  # Rate limits are counted in the controller cache store: start every example from zero.
  config.before do
    ActionController::Base.cache_store.clear
    ActionController::API.cache_store.clear
  end
end
