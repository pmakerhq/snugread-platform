require "capybara/rspec"
require "capybara/playwright"

# System specs run in headless Chromium through Playwright (npx playwright install chromium).
Capybara.register_driver(:playwright) do |app|
  Capybara::Playwright::Driver.new(app, playwright_cli_executable_path: Rails.root.join("node_modules/.bin/playwright").to_s, browser_type: :chromium, headless: ENV["HEADED"].blank?)
end

Capybara.default_max_wait_time = 5
# Icon-only controls are found by their aria-label, as assistive technology does.
Capybara.enable_aria_label = true

RSpec.configure do |config|
  # Wide enough for the header browse tabs (from 1440px).
  config.before(:each, type: :system) { driven_by :playwright, screen_size: [ 1440, 900 ] }
end
