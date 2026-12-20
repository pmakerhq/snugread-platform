require "rails_helper"

RSpec.describe "Reading statistics", type: :system do
  let(:user) { create(:user) }
  let(:emma) { create(:book, title: "Emma", status: "ready") }
  let(:persuasion) { create(:book, title: "Persuasion", status: "ready") }

  before do
    create(:reading_session, user: user, book: emma, started_at: 2.days.ago, ended_at: 2.days.ago + 90.minutes, pages_read: 120, progress_delta: 0.3, finished: true)
    create(:reading_session, user: user, book: persuasion, started_at: 20.days.ago, ended_at: 20.days.ago + 30.minutes, pages_read: 40, progress_delta: 0.2)
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    open_account_menu
    click_link "Statistics"
  end

  it "shows the totals and switches periods without a full page load" do
    expect(page).to have_css(".sr-stat", text: "Time read\n2 h 00 min")
    expect(page).to have_css(".sr-stat", text: "Pages read\n160")
    expect(page).to have_css(".sr-stat", text: "Books finished\n1")
    expect(page).to have_css(".sr-row", text: "Persuasion")

    click_link "Week"

    expect(page).to have_css(".sr-stat", text: "Time read\n1 h 30 min")
    expect(page).to have_no_css(".sr-row", text: "Persuasion")
    expect(page).to have_css(".sr-tab[aria-current=page]", text: "Week")
    expect(page).to have_current_path(stats_path(period: "week"))
  end

  it "offers an accessible text alternative to the chart" do
    expect(page).to have_css("svg[role=img] rect", minimum: 30)
    expect(page).to have_css("table.sr-sr-only tbody tr", minimum: 30, visible: :all)
    expect(page).to have_link("Export CSV", href: stats_path(format: :csv))
  end
end
