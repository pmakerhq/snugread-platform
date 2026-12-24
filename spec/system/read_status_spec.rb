require "rails_helper"

RSpec.describe "Read status", :library_roots, type: :system do
  let(:library) { create(:library, name: "Novels") }

  before do
    create(:book, library:, title: "Emma", sort_title: "emma", status: "ready")
    create(:book, library:, title: "Persuasion", sort_title: "persuasion", status: "ready")

    user = create(:user)
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    page.has_content?("Novels")
  end

  it "marks a book To read, finds it in My books, then marks it Read" do # rubocop:disable RSpec/ExampleLength
    click_link "Emma"
    click_button "To read"
    expect(page).to have_css("button[aria-pressed=true]", text: "To read")
    expect(page).to have_css(".sr-pill", text: "To read")

    click_link "My books"
    click_link "To read"
    expect(page).to have_css("h1", text: "My books")
    expect(page).to have_link("Emma")
    expect(page).to have_no_link("Persuasion")

    click_link "Emma"
    click_button "Read"
    expect(page).to have_css("button[aria-pressed=true]", text: "Read")
    click_button "Clear"
    expect(page).to have_no_css("button[aria-pressed=true]")
  end

  it "sets the status from a card menu and filters the library" do
    find("#library_books").find_link("Persuasion").hover
    find("button[aria-label='Reading status for Persuasion']").click
    click_button "Reading"
    expect(page).to have_css(".sr-pill", text: "Reading")

    select "No status", from: "Status"
    expect(find("#library_books")).to have_link("Emma")
    expect(find("#library_books")).to have_no_link("Persuasion")
  end
end
