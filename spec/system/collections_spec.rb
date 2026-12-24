require "rails_helper"

RSpec.describe "Collections", :library_roots, type: :system do
  let(:library) { create(:library, name: "Novels") }
  let(:user) { create(:user) }

  before do
    create(:book, library: library, title: "La Fortune", sort_title: "la fortune", status: "ready")
    user
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    page.has_content?("Novels")
  end

  it "creates a collection from the book page, then removes the book from the collection page" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
    within("#library_books") { click_link "La Fortune" }
    expect(page).to have_css("h1", text: "La Fortune")

    find("summary", text: "Add to collection").click
    fill_in "New collection", with: "To lend"
    click_button "Create and add"
    expect(page).to have_css("a.sr-pill", text: "To lend")
    expect(page).to have_css("button[aria-pressed='true']", text: "To lend")

    # Toggling stays in the open menu and keeps the keyboard on the control.
    find("button[aria-pressed='true']", text: "To lend").click
    expect(page).to have_css("button[aria-pressed='false']", text: "To lend")
    expect(page).to have_no_css("a.sr-pill", text: "To lend")
    find("button[aria-pressed='false']", text: "To lend").click
    expect(page).to have_css("a.sr-pill", text: "To lend")

    find("summary", text: "Add to collection").send_keys(:escape)
    expect(page).to have_no_css("details[open]")

    click_link "Collections"
    expect(page).to have_css("h1", text: "Collections")
    click_link "To lend"
    expect(page).to have_css("h1", text: "To lend")
    expect(page).to have_content("1 book")
    expect(page).to have_css(".sr-book__title", text: "La Fortune")

    click_button "Remove from collection"
    expect(page).to have_no_css(".sr-book__title", text: "La Fortune")
    expect(page).to have_content("No books")
  end

  it "renames and deletes a collection" do
    visit collections_path
    expect(page).to have_content("No collections yet")
    click_link "Create your first collection", match: :first
    fill_in "Name", with: "Summer 2026"
    click_button "Create collection"
    expect(page).to have_css("h1", text: "Summer 2026")

    click_link "Edit"
    fill_in "Name", with: "Winter 2026"
    click_button "Save changes"
    expect(page).to have_css("h1", text: "Winter 2026")

    accept_confirm { click_button "Delete" }
    expect(page).to have_content("Collection deleted")
    expect(page).to have_content("No collections yet")
    expect(Book.count).to eq(1)
  end
end
