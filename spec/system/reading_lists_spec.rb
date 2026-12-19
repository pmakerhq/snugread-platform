require "rails_helper"

RSpec.describe "Reading lists", :library_roots, type: :system do
  let(:library) { create(:library, name: "Novels") }
  let(:user) { create(:user) }
  let!(:books) { Array.new(3) { |n| create(:book, library: library, title: "Volume #{n + 1}", sort_title: "volume #{n + 1}", status: "ready") } }

  before do
    user
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    page.has_content?("Novels")
  end

  def titles = all("ol li .sr-link, ol li p.font-semibold", minimum: 1).map(&:text)

  it "builds a list from book pages and offers the next book" do
    click_link "Volume 1"
    find("summary", text: "Add to reading list").click
    fill_in "New reading list", with: "Saga order"
    click_button "Create and add"
    expect(page).to have_css("button[aria-pressed='true']", text: "Saga order")
    ReadingList.last.add(books[1])
    visit book_path(books[0])
    expect(page).to have_text("Up next in Saga order: Volume 2")
    click_link "Volume 2"
    expect(page).to have_css("h1", text: "Volume 2")
    find("summary", text: "Add to reading list").click
    expect(page).to have_css("button[aria-pressed='true']", text: "Saga order")
    expect(page).to have_no_text("Up next in")
  end

  it "reorders with the Move up and Move down buttons and keeps focus on the moved row" do # rubocop:disable RSpec/ExampleLength
    list = create(:reading_list, user: user, name: "Club")
    books.each { |book| list.add(book) }
    visit reading_list_path(list)
    expect(titles).to eq([ "Volume 1", "Volume 2", "Volume 3" ])
    expect(page).to have_button("Move up: Volume 1", disabled: true)

    click_button "Move down: Volume 1"
    expect(page).to have_css("[role=status]", text: "Moved to position 2", visible: :all)
    expect(titles).to eq([ "Volume 2", "Volume 1", "Volume 3" ])
    expect(page.evaluate_script("document.activeElement.getAttribute('aria-label')")).to eq("Move down: Volume 1")

    visit reading_list_path(list)
    expect(titles).to eq([ "Volume 2", "Volume 1", "Volume 3" ])

    click_button "Remove from list: Volume 2"
    expect(page).to have_content("2 books")
    expect(titles).to eq([ "Volume 1", "Volume 3" ])
  end

  it "renames and deletes a list" do
    visit reading_lists_path
    expect(page).to have_content("No reading lists yet")
    click_link "Create your first reading list", match: :first
    fill_in "Name", with: "Summer"
    click_button "Create reading list"
    expect(page).to have_css("h1", text: "Summer")
    expect(page).to have_content("This reading list is empty")

    click_link "Edit"
    fill_in "Name", with: "Winter"
    click_button "Save changes"
    expect(page).to have_css("h1", text: "Winter")

    accept_confirm { click_button "Delete" }
    expect(page).to have_content("Reading list deleted")
    expect(Book.count).to eq(3)
  end
end
