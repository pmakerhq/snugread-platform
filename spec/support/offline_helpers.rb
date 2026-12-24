# Cuts the network of the browser for real (pages and service worker alike), and reads what it keeps.
module OfflineHelpers
  # In front of the app while the network is cut; a Regexp only cuts the paths it matches.
  class ServerDown
    class << self
      attr_accessor :active
    end

    def initialize(app) = @app = app
    def call(env) = down?(env["PATH_INFO"]) ? [ 503, {}, [] ] : @app.call(env)

    private
      def down?(path) = self.class.active.is_a?(Regexp) ? self.class.active.match?(path) : self.class.active
  end

  # Chromium still lets out the last request of a closing page (keepalive): the server is down too.
  def go_offline(offline = true) # rubocop:disable Style/OptionalBooleanParameter
    # First: the page sends what waits as soon as it is online.
    ServerDown.active = offline
    page.driver.with_playwright_page { |pw| pw.context.offline = offline }
  end

  def go_online = go_offline(false)

  # Opens a page the way a reader does without network: a full navigation, answered by the service worker.
  def navigate(path)
    url = URI.join(page.current_url, path).to_s
    page.driver.with_playwright_page { |pw| pw.goto(url) }
  end

  def sign_in_to_keep(user)
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    expect(page).to have_css("#account_menu_button")
    page.driver.with_playwright_page { |pw| pw.evaluate("navigator.serviceWorker.ready.then(() => true)") }
  end

  def keep_on_this_device(book)
    visit book_path(book)
    click_button "Keep on this device"
    expect(page).to have_css(".sr-pill", text: "On this device", wait: 30)
  end

  def kept_caches = page.driver.with_playwright_page { |pw| pw.evaluate("caches.keys()") }.grep(/snugread-book/)

  # What waits to be sent, from IndexedDB.
  def waiting_changes
    page.driver.with_playwright_page { |pw| pw.evaluate(<<~JS) }
      () => new Promise(resolve => {
        const opening = indexedDB.open("snugread")
        opening.onsuccess = () => {
          const reading = opening.result.transaction("changes").objectStore("changes").getAll()
          reading.onsuccess = () => { opening.result.close(); resolve(reading.result.filter(({ sent }) => !sent).length) }
        }
      })
    JS
  end

  # Capybara only waits for the page; this waits for the server or the browser's stores.
  def eventually(seconds = 20)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + seconds
    begin
      yield
    rescue RSpec::Expectations::ExpectationNotMetError, ActiveRecord::RecordNotFound, Enumerable::SoleItemExpectedError
      raise if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
      sleep 0.1
      retry
    end
  end
end

RSpec.configure do |config|
  config.include OfflineHelpers, type: :system
  app = OfflineHelpers::ServerDown.new(Rails.application)
  config.prepend_before(type: :system) { Capybara.app = app }
  config.after(type: :system) { OfflineHelpers::ServerDown.active = false }
end
