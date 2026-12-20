require "rails_helper"

RSpec.describe "Search", :library_roots, type: :system do
  it "finds a book from a phrase typed in the navigation search" do # rubocop:disable RSpec/ExampleLength
    library = create(:library)
    path = sample_books.epub(Pathname(library.path).join("tale.epub"), title: "The Tale", author: "Ann Writer", text: "Meanwhile the lighthouse keeper whistled a tune.")
    book = create(:book, library: library, status: "ready", title: "The Tale", relative_path: "tale.epub", file_mtime: File.mtime(path))
    SearchIndexJob.perform_now(book.id)
    user = create(:user)
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    page.has_button?("account_menu_button")

    fill_in "Search library", with: "lighthouse keeper whis"
    find("input[type=search]").send_keys(:enter)

    expect(page).to have_content("1 book found")
    expect(page).to have_css("mark", text: "keeper")
    expect(page).to have_css("mark", text: "whistled")
    expect(page).to have_link("The Tale", href: book_path(book))

    fill_in "Search library", with: "zzzqqq"
    find("input[type=search]").send_keys(:enter)
    expect(page).to have_content("No books match “zzzqqq”")

    fill_in "Search library", with: "lighthouse"
    find("input[type=search]").send_keys(:enter)
    click_link "The Tale"
    expect(page).to have_current_path(book_path(book))
  end
end
