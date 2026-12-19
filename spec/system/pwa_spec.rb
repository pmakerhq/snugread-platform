require "rails_helper"

RSpec.describe "PWA", type: :system do
  before { create(:user) }

  it "registers the service worker" do
    visit new_session_path

    scope = page.driver.with_playwright_page { |pw| pw.evaluate("navigator.serviceWorker.ready.then((r) => r.scope)") }
    expect(scope).to end_with("/")
  end

  it "shows the offline page when the network is down" do
    visit new_session_path
    url = page.current_url
    page.driver.with_playwright_page do |pw|
      pw.evaluate("navigator.serviceWorker.ready.then(() => true)")
      pw.reload # let the worker take control of the page
      pw.context.offline = true
      pw.goto(url)
    end

    expect(page).to have_content("You're offline")
  end
end
