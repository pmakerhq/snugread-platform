require "rails_helper"

RSpec.describe "Duplicated pages", :library_roots, type: :system do
  let(:library) { create(:library, name: "Comics") }
  let(:series) { Series.create!(name: "Cycle") }

  before do
    3.times do |i|
      book = create(:book, library:, title: "Volume #{i + 1}", sort_title: "volume #{i + 1}", format: "cbz", status: "ready", series:, series_position: i + 1)
      book.comic_pages.create!(position: 1, entry_name: "1.png", sha256: "a" * 64, dhash: "ab" * 8)
      book.comic_pages.create!(position: 2, entry_name: "2.png", sha256: "b" * 64, dhash: "cd" * 8, repeated_in_book: true) if i.zero?
    end
    user = create(:user)
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    page.has_content?("Comics")
  end

  it "reports flagged pages on the book page and the series page" do
    visit series_path(series)
    scroll_to(find("#duplicated_pages"))
    expect(page).to have_css("#duplicated_pages", text: "Duplicated pages by volume")
    expect(page).to have_css("#duplicated_pages li", text: "Volume 1 · 2 duplicated pages")
    expect(page).to have_css("#duplicated_pages li", text: "Volume 2 · 1 duplicated page")

    click_link "Volume 1", match: :first
    scroll_to(find("#duplicated_pages"))
    expect(page).to have_css("#duplicated_pages li", text: "Page 1 · Appears in 3 volumes of this series")
    expect(page).to have_css("#duplicated_pages li", text: "Page 2 · Repeated in this book")
  end
end
