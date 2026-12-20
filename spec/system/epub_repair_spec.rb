require "rails_helper"

RSpec.describe "EPUB repair", :backup_root, :library_roots, type: :system do
  let(:library) { create(:library) }
  let(:path) { Pathname(library.path).join("emma.epub") }
  let!(:book) do
    sample_books.epub(path, title: "Emma", author: "Jane Austen", text: EpubDefects::CAFE)
    break_encoding(path)
    break_toc(path)
    create(:book, library: library, title: "Emma", relative_path: "emma.epub", status: "ready", language: "en",
                  checksum: Digest::SHA256.file(path).hexdigest, file_size: path.size, file_mtime: path.mtime)
  end

  def sign_in(user)
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    page.has_button?("account_menu_button")
  end

  it "checks an EPUB in place, queues the repair and reports it" do
    sign_in(create(:user, :admin))
    visit book_path(book)

    click_link "Check EPUB"
    expect(page).to have_content("1 chapter declares the wrong text encoding")
    expect(page).to have_content("4 table-of-contents links point nowhere")

    click_button "Repair EPUB"
    expect(page).to have_css("[role=status]", text: "Repairing")
    expect(page).to have_css("a[aria-disabled=true]", text: "Check EPUB")
    expect(EpubRepairJob).to have_been_enqueued.with(book, anything)

    EpubRepairJob.perform_now(book)
    visit book_path(book)

    expect(page).to have_content("Repaired")
    expect(page).to have_content("Original kept")
    click_link "Check EPUB"
    expect(page).to have_content("No problems found")
  end

  it "explains why a read-only library cannot be repaired" do
    external = create(:library, kind: :external, path: external_root.tap(&:mkpath).to_s)
    sample_books.epub(Pathname(external.path).join("emma.epub"), title: "Emma", author: "Jane Austen")
    break_toc(Pathname(external.path).join("emma.epub"))
    ro_book = create(:book, library: external, title: "Emma", relative_path: "emma.epub", status: "ready")
    sign_in(create(:user, :admin))

    visit book_path(ro_book)
    click_link "Check EPUB"

    expect(page).to have_content("This library is read-only")
    expect(page).to have_button("Repair EPUB", disabled: true)
  end

  it "lists repairs, filtered by status" do
    create(:epub_repair, book: book, status: "repaired")
    create(:epub_repair, book: book, status: "failed", error_message: "epub_repairs.errors.protected")
    sign_in(create(:user, :admin))

    visit epub_repairs_path
    expect(page).to have_content("Repaired").and have_content("Failed")

    select "Failed", from: "Status"
    click_button "Filter"
    expect(page).to have_content("Failed")
    expect(page).to have_no_css("td", text: "Repaired")
    click_link "Emma"
    expect(page).to have_content("This file is protected")
  end
end
