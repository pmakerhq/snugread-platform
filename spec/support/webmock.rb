require "webmock/rspec"

# No spec reaches the network; Capybara and Playwright talk to the local server.
WebMock.disable_net_connect!(allow_localhost: true)

RSpec.configure do |config|
  config.before { Enrichment.min_interval = 0 }
end
