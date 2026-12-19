module AuthenticationHelpers
  PASSWORD = "correct horse battery".freeze

  def sign_in_as(user)
    post session_path, params: { email_address: user.email_address, password: PASSWORD }
  end
end

RSpec.configure do |config|
  config.include AuthenticationHelpers, type: :request
end

RSpec.configure do |config|
  config.include ActiveSupport::Testing::TimeHelpers
end

RSpec.configure do |config|
  # Rate limits are counted in the controller cache store: start every example from zero.
  config.before { ActionController::Base.cache_store.clear }
end
