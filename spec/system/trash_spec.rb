require "rails_helper"

RSpec.describe "Trash", :backup_root, :library_roots, type: :system do
  let(:admin) { create(:user, :admin) }
  let(:library) { create(:library, name: "Novels") }
  let!(:emma) do
    Pathname(library.path).tap(&:mkpath).join("Emma.epub").write("content of Emma")
    create(:book, library: library, relative_path: "Emma.epub", title: "Emma", sort_title: "emma", status: "ready")
  end

  def sign_in(user)
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    page.has_content?("Novels")
  end

  it "deletes a book to the trash and restores it with its reading progress" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
    create(:reading_progress, book: emma, user: admin)
    sign_in(admin)
    visit book_path(emma)

    click_button "Delete"
    within("dialog[open]") do
      expect(page).to have_css("h2", text: "Delete “Emma”")
      click_button "Move to trash"
    end
    expect(page).to have_content("“Emma” moved to the trash")
    expect(emma.reload.removed_at).to be_present

    visit admin_trash_index_path
    expect(page).to have_css("h1", text: "Trash")
    expect(page).to have_content("1 book")
    click_button "Restore Emma"

    expect(page).to have_content("“Emma” restored to Emma.epub")
    expect(page).to have_content("Nothing in the trash")
    expect(emma.reload.removed_at).to be_nil
    expect(emma.reading_progresses.count).to eq(1)
  end
end
