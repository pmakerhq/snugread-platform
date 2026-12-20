require "rails_helper"

RSpec.describe "Browse", :library_roots, type: :system do
  let(:library) { create(:library, name: "Novels") }
  let(:zola) { Author.for_name("Emile Zola") }
  let(:series) { Series.create!(name: "Rougon-Macquart") }

  before do
    fortune = create(:book, library: library, title: "La Fortune", sort_title: "la fortune", status: "ready", series: series, series_position: 1, created_at: 3.days.ago)
    attach_cover(fortune)
    create(:book, library: library, title: "La Faute", sort_title: "la faute", status: "ready", series: series, series_position: 5, created_at: 2.days.ago)
    create(:book, library: library, title: "Therese", sort_title: "therese", status: "ready", created_at: 1.day.ago)
    Book.find_each { |book| book.book_authors.create!(author: zola, position: 0) }

    user = create(:user)
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    page.has_content?("Novels")
  end

  it "navigates library, book, author, series and back to a book with Turbo" do # rubocop:disable RSpec/ExampleLength
    expect(page).to have_css("h1", text: "Novels")
    click_link "La Faute"
    expect(page).to have_css("h1", text: "La Faute")
    scroll_to(find("#related_series")) # lazy frames load when they come into view
    expect(page).to have_css("#related_series", text: "La Fortune")

    click_link "Emile Zola", match: :first
    expect(page).to have_css("h1", text: "Emile Zola")
    click_link "Rougon-Macquart"
    expect(page).to have_css("h1", text: "Rougon-Macquart")
    click_link "La Fortune"
    expect(page).to have_css("h1", text: "La Fortune")
    expect(page).to have_css("img[alt='La Fortune']")
  end

  it "sorts the library grid inside its frame" do
    select "Recently added", from: "Sort by"
    expect(page).to have_current_path(/sort=added/)
    # One retrying assertion on the order: the old cards also contain "Therese" until the frame swaps.
    expect(find("#library_books")).to have_text(/Therese.*La Faute.*La Fortune/m)
  end

  it "reaches the main sections from the navigation" do
    click_link "Series"
    expect(page).to have_css("h1", text: "Series")
    click_link "Authors"
    expect(page).to have_css("h1", text: "Authors")
    click_link "Libraries"
    expect(page).to have_css("h1", text: "Libraries")
    click_link "Novels"
    expect(page).to have_css("h1", text: "Novels")
  end
end
