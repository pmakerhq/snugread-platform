require "rails_helper"

RSpec.describe "Tonight", :library_roots, type: :system do
  let!(:user) { create(:user) }
  let(:library) { create(:library, name: "Novels") }

  before do
    { "Emma" => 5_000, "Persuasion" => 80_000 }.each_with_index do |(title, words), index|
      create(:book, library:, title:, sort_title: title.downcase, status: "ready", word_count: words, created_at: (index + 1).days.ago)
    end
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    find("#tonight_book", text: "Emma")
  end

  it "moves on by keyboard without leaving the page, and remembers the device's day" do
    find_button("Something else").send_keys(:enter)

    expect(page).to have_css("#tonight_book", text: "Persuasion")
    expect(page).to have_current_path(library_path(library.slug))
    expect(page).to have_button("Something else", focused: true)
    zone = ActiveSupport::TimeZone[page.evaluate_script("Intl.DateTimeFormat().resolvedOptions().timeZone")]
    expect(TonightRefusal.sole.expires_at.in_time_zone(zone).hour).to eq(4)

    click_button "Something else"
    expect(page).to have_text("That's all for today")
    click_button "Bring them back"
    find("#tonight_book", text: "Emma")
  end

  it "answers how long do you have, keeps the answer on a live update and drops a refused book from it" do
    find("label", text: "25 min").click
    expect(page).to have_css("#tonight_fits", text: "The whole book")

    create(:book, library:, title: "Zadig", sort_title: "zadig", status: "ready", created_at: 9.days.ago)
    page.execute_script("Turbo.session.refresh(document.baseURI)")
    expect(page).to have_text("3 books")
    expect(page).to have_css("#tonight_fits", text: "The whole book")
    expect(page).to have_checked_field("25 min", visible: :all)

    click_button "Something else"
    expect(page).to have_css("#tonight_fits", text: "About 25 pages")
    expect(page).to have_no_css("#tonight_fits", text: "Emma")
  end

  it "gives a book without a cover image its full cover" do
    ratio = page.evaluate_script("(r => r.height / r.width)(document.querySelector('#tonight .sr-book__cover').getBoundingClientRect())")
    expect(ratio).to be_within(0.01).of(1.5)
  end
end
