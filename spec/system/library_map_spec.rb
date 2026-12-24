require "rails_helper"

RSpec.describe "Search by meaning and the library map", :library_roots, type: :system do
  let!(:user) { create(:user) }

  before do
    drawn_library
    create(:book, library: Library.first, status: "ready", title: "Moby Dick", description: "A captain hunts a whale.", search_indexed_at: Time.current)
    read_meanings
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    expect(page).to have_button("account_menu_button") # rubocop:disable RSpec/ExpectInHook -- signed in before going on
  end

  it "finds a book by what it is about" do
    fill_in "Search library", with: "la chasse de la baleine blanche"
    find("input[type=search]").send_keys(:enter)

    expect(page).to have_css("h2", text: "Closest books")
    expect(page).to have_text("What it is about: A captain hunts a whale.")
    click_link "Moby Dick"
    expect(page).to have_css("h1", text: "Moby Dick")
  end

  it "goes from the menu to a neighbourhood, and to the next, by keyboard" do
    open_account_menu
    click_link "Library map"
    expect(page).to have_css(".sr-map > li", count: 4)

    find_link("Whaling").send_keys(:enter)
    expect(page).to have_css("h1", text: "Whaling")
    find_link("Gardening").send_keys(:enter)
    expect(page).to have_css("h1", text: "Gardening")
    click_link "Back to Library map"
    click_link "List"
    expect(page).to have_css("li.sr-row", count: 4, text: /Books such as:.*Next to:/m)
  end

  it "pans over the map on a phone without moving the page, and follows the focus" do
    page.current_window.resize_to(390, 844)
    visit map_path
    last = all(".sr-area__name").last
    page.execute_script("arguments[0].focus()", last)

    expect(page.evaluate_script("document.documentElement.scrollWidth - innerWidth")).to be <= 0
    expect(page.evaluate_script("document.querySelector('.sr-map__pan').scrollLeft")).to be > 100
    expect(page.evaluate_script("arguments[0].getBoundingClientRect().right <= innerWidth", last)).to be(true)
  end
end
