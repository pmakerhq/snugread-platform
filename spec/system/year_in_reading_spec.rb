require "rails_helper"

RSpec.describe "Year in reading", type: :system do
  let(:user) { create(:user) }
  let(:emma) { create(:book, title: "Emma", status: "ready") }

  before do
    at = Time.utc(Time.current.year, 1, 1, 0, 30)
    create(:reading_session, user: user, book: emma, started_at: at, ended_at: at + 95.minutes, finished: true)
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    open_account_menu
    click_link "Statistics"
  end

  it "goes from the statistics to the year, and saves its poster as an image", :aggregate_failures do
    # The browser's own zone decides which year the first minutes of January belong to.
    zone = ActiveSupport::TimeZone[page.evaluate_script("Intl.DateTimeFormat().resolvedOptions().timeZone")]
    year = Time.utc(Time.current.year, 1, 1, 0, 30).in_time_zone(zone).year
    click_link "Year in reading"

    expect(page).to have_current_path(stats_year_path(year))
    expect(page).to have_css("h1", text: "#{year} in reading")
    expect(page).to have_text("1 h 35 min with one book, finished")
    expect(page).to have_button("Download the poster", disabled: false)

    download = nil
    page.driver.with_playwright_page { |browser| download = browser.expect_download { click_button "Download the poster" } }
    image = Vips::Image.new_from_file(download.path.to_s)
    expect(download.suggested_filename).to eq("snugread-#{year}.png")
    expect([ image.get("vips-loader"), image.width, image.height ]).to eq([ "pngload", 1200, 1800 ])
  end
end
