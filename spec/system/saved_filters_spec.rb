require "rails_helper"

RSpec.describe "Saved filters", :library_roots, type: :system do
  let(:user) { create(:user) }

  before do
    create(:book, title: "Astérix", sort_title: "asterix", language: "fr", format: "cbz")
    create(:book, title: "Tintin", sort_title: "tintin", language: "fr", format: "epub")
    create(:book, title: "Dune", sort_title: "dune", language: "en", format: "cbz")
    user
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    page.has_content?("All books")
  end

  it "combines filters, saves them, reopens from the sidebar and removes a chip" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
    visit books_path
    expect(page).to have_content("3 books")

    find("summary", text: "Filters").click
    select "fr", from: "Language"
    expect(page).to have_content("2 books")
    check "CBZ"
    expect(page).to have_content("1 book")
    expect(page).to have_css(".sr-book__title", text: "Astérix")
    expect(page).to have_no_css(".sr-book__title", text: "Tintin")
    expect(page).to have_current_path(/language=fr/)

    find("summary", text: "Save this filter").click
    fill_in "Name", with: "French comics"
    click_button "Save filter"
    expect(page).to have_css("a[aria-current='page']", text: "French comics")

    visit books_path
    expect(page).to have_content("3 books")
    click_link "French comics"
    expect(page).to have_content("1 book")
    expect(page).to have_css(".sr-book__title", text: "Astérix")

    click_link "Remove filter: Format: CBZ"
    expect(page).to have_content("2 books")
    expect(page).to have_css(".sr-book__title", text: "Tintin")
  end
end
