require "rails_helper"

RSpec.describe "Duplicates", :library_roots, type: :system do
  before do
    library = create(:library)
    create(:book, library: library, title: "Emma", checksum: "a" * 64, relative_path: "emma-one.epub")
    create(:book, library: library, title: "Emma", checksum: "a" * 64, relative_path: "emma-two.epub", format: "pdf")
    DuplicateGroup.create!(kind: :same_file, match_key: "a" * 64)
    admin = create(:user, :admin)
    visit new_session_path
    fill_in "Email address", with: admin.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    page.has_content?("Signed in as")
    click_link "Duplicates", match: :first
  end

  it "lets an admin keep one book, which marks the other as a duplicate" do
    first("label", text: "Keep this one").click
    click_button "Keep"

    expect(page).to have_content("Keeping Emma").and have_content("No duplicates found")
    click_link "Resolved"
    expect(page).to have_css(".sr-pill--warning", text: "Duplicate")

    visit book_path(Book.where.not(id: DuplicateGroup.last.kept_book_id).first)
    expect(page).to have_css(".sr-pill--warning", text: "Duplicate")
  end

  it "marks the fields that differ between the copies" do
    expect(page).to have_css("dd", text: /PDF\s*Differs/).and have_css("dd", text: /EPUB\s*Differs/)
    expect(page).to have_no_css("h3 + .sr-pill", text: "Differs")
  end

  it "brings a dismissed group back when reopened" do
    click_button "Not duplicates"
    expect(page).to have_content("No duplicates found")

    click_link "Resolved"
    click_button "Reopen"
    click_link "Open"

    expect(page).to have_css("section h2", text: "Same file")
  end
end
