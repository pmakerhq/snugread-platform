require "rails_helper"

RSpec.describe "Metadata enrichment", :library_roots, type: :system do
  let!(:book) { create(:book, library: create(:library), status: "ready", title: "Emma") }

  def sign_in(user)
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    expect(page).to have_button("account_menu_button")
  end

  it "lets an admin queue a lookup from the book page" do
    sign_in create(:user, :admin)
    visit book_path(book)

    click_button "Find missing metadata"

    expect(page).to have_content("Looking up…")
    expect(page).to have_no_button("Find missing metadata")
    expect(MetadataEnrichmentJob).to have_been_enqueued.with(book.id)
  end

  it "hides the button from members" do
    sign_in create(:user)
    visit book_path(book)

    expect(page).to have_content("Emma")
    expect(page).to have_no_button("Find missing metadata")
  end
end
