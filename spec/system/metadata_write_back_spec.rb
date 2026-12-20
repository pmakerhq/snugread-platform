require "rails_helper"

RSpec.describe "Metadata write-back", :backup_root, :library_roots, type: :system do
  let(:library) { create(:library, name: "Novels") }
  let(:path) { Pathname(library.path).join("emma.epub") }
  let!(:book) do
    sample_books.epub(path, title: "Emma", author: "Jane Austen")
    create(:book, library: library, relative_path: "emma.epub", title: "Emma", sort_title: "Emma", status: "ready",
                  checksum: Digest::SHA256.file(path).hexdigest, file_size: path.size, file_mtime: path.mtime)
  end

  before do
    user = create(:user, :admin)
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    page.has_content?("Novels")
  end

  it "saves an edit into the EPUB and says so on the book page" do
    visit edit_book_path(book)
    fill_in "Title", with: "Emma, Revised"
    click_button "Save changes"
    expect(page).to have_css("h1", text: "Emma, Revised")

    perform_enqueued_jobs(only: MetadataWriteBackJob)
    visit book_path(book)

    expect(page).to have_content("Metadata saved in the file on")
    expect(Extractors::Epub.call(path).title).to eq("Emma, Revised")
  end

  it "tells that a MOBI keeps its changes in SnugRead only" do
    sample_books.mobi(Pathname(library.path).join("doc.mobi"), title: "Doc")
    mobi = create(:book, library: library, relative_path: "doc.mobi", format: "mobi", title: "Doc", sort_title: "Doc", status: "ready")

    visit book_path(mobi)

    expect(page).to have_content("Changes are kept in SnugRead only for this format.")
  end
end
