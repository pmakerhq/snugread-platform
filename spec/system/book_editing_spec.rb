require "rails_helper"

RSpec.describe "Book editing", :library_roots, type: :system do
  let(:library) { create(:library, name: "Novels") }
  let!(:book) { create(:book, library: library, title: "Old Title", sort_title: "Old Title", status: "ready") }

  before do
    book.book_authors.create!(author: Author.for_name("First Author"), position: 0)
    user = create(:user, :admin)
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    page.has_content?("Novels")
  end

  it "edits the title and the authors, reorders them with the keyboard buttons and shows the lock" do # rubocop:disable RSpec/ExampleLength
    visit book_path(book)
    click_link "Edit"
    expect(page).to have_css("h1", text: "Edit book")

    fill_in "Title", with: "New Title"
    click_button "Add an author"
    all("input[aria-label='Author name']").last.set("Second Author")
    all("button[aria-label='Move up']").last.click
    expect(all("input[aria-label='Author name']").map(&:value)).to eq([ "Second Author", "First Author" ])
    click_button "Save changes"

    expect(page).to have_content("Book saved.")
    expect(page).to have_css("h1", text: "New Title")
    expect(page).to have_content("Second Author, First Author")

    click_link "Edit"
    expect(page).to have_content("Edited manually, protected from automatic updates", minimum: 2)
    check "book_unlock_title"
    click_button "Save changes"
    click_link "Edit"
    expect(book.reload.locked_fields).to eq([ "authors" ])
  end

  it "shows an inline error for an invalid ISBN and saves nothing" do
    visit edit_book_path(book)
    fill_in "ISBN", with: "123"
    click_button "Save changes"

    expect(page).to have_css("#book_isbn_error", text: "not a valid ISBN")
    expect(page).to have_link("ISBN is not a valid ISBN-10 or ISBN-13", href: "#book_isbn")
    expect(book.reload.isbn).to be_nil
  end

  it "uploads a cover, shows it and locks it" do # rubocop:disable RSpec/ExampleLength
    path = Rails.root.join("tmp/system-cover.png")
    File.binwrite(path, Snugread::SampleBooks.cover_image("Cover", "Book", format: ".png", width: 200, height: 300))
    visit edit_book_path(book)
    attach_file "New cover", path
    click_button "Upload cover"

    expect(page).to have_content("Cover replaced.")
    expect(page).to have_css("img[src*='rails/active_storage']")
    expect(page).to have_content("Edited manually, protected from automatic updates")
    expect(book.reload.cover).to be_attached
  ensure
    FileUtils.rm_f(path)
  end
end
