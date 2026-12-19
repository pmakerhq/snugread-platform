require "rails_helper"

RSpec.describe "Bookmarks", :library_roots, type: :system do
  let(:library) { create(:library, name: "Novels") }
  let(:user) { create(:user) }
  let!(:epub) do
    sample_books.epub(Pathname(library.path).join("emma.epub"), title: "Emma", author: "Jane Austen", chapters: 3)
    create(:book, library: library, relative_path: "emma.epub", format: "epub", status: "ready", title: "Emma")
  end

  before do
    user
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    page.has_content?("Novels")
  end

  def open_epub(path = book_reader_path(epub))
    visit path
    expect(page).to have_css("[data-reader-target='stage'] foliate-view")
    expect(page).to have_no_css("[data-reader-target='loading']:not([hidden])")
  end

  def open_chapter(title)
    click_button "Table of contents"
    within("dialog.sr-drawer[open]") { click_button title }
    expect(page).to have_css("[data-reader-target='chapter']", text: title)
    expect(page).to have_no_css("dialog[open]")
  end

  # The button flips at once; the request finishes a little later.
  def expect_bookmarks(count)
    page.document.synchronize(10) { raise Capybara::ExpectationNotMet, "expected #{count} bookmarks" unless user.bookmarks.count == count }
  end

  def toggle_button = find("button[aria-label='Bookmark this page']:not([disabled])")

  it "bookmarks an EPUB chapter, opens it from the panel, renames and deletes it" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
    open_epub
    open_chapter("Chapter 2")
    expect(toggle_button["aria-pressed"]).to eq("false")
    toggle_button.click
    expect(page).to have_css("button[aria-label='Bookmark this page'][aria-pressed='true']")
    expect_bookmarks(1)
    expect(user.bookmarks.sole.label).to eq("Chapter 2")

    open_chapter("Chapter 1")
    expect(page).to have_css("button[aria-label='Bookmark this page'][aria-pressed='false']")

    click_button "Bookmarks"
    within("dialog[open]") do
      expect(page).to have_css("ul[aria-label='Bookmarks'] li", count: 1)
      find("a[href*='reader?bookmark']").click
    end
    expect(page).to have_css("[data-reader-target='chapter']", text: "Chapter 2")
    expect(page).to have_css("button[aria-label='Bookmark this page'][aria-pressed='true']")

    click_button "Bookmarks"
    within("dialog[open]") do
      click_link "Rename bookmark Chapter 2"
      fill_in "Bookmark name", with: "The good part"
      click_button "Save"
      expect(page).to have_css("a[href*='reader?bookmark']", text: "The good part")
    end
    expect(user.bookmarks.sole.label).to eq("The good part")

    within("dialog[open]") do
      accept_confirm { click_button "Delete bookmark The good part" }
      expect(page).to have_text("No bookmarks yet. Press B or the bookmark button to add one.")
    end
    expect_bookmarks(0)
  end

  it "toggles with the b key without creating duplicates and removes the bookmark on the second press" do # rubocop:disable RSpec/ExampleLength
    open_epub
    open_chapter("Chapter 3")
    find("button[aria-label='Bookmark this page']:not([disabled])")
    find("[data-reader-target='stage']").send_keys("b")
    expect(page).to have_css("button[aria-label='Bookmark this page'][aria-pressed='true']")
    expect_bookmarks(1)
    expect(page).to have_css("[data-reader-bookmark-target='item']", visible: :all, count: 1)

    find("[data-reader-target='stage']").send_keys("b")
    expect(page).to have_css("button[aria-label='Bookmark this page'][aria-pressed='false']")
    expect_bookmarks(0)
  end

  it "opens the reader at a bookmark from the book page" do # rubocop:disable RSpec/ExampleLength
    create(:bookmark, user: user, book: epub, label: "Marked", locator: {
      "href" => "chapter3.xhtml", "title" => "Chapter 3", "locations" => { "totalProgression" => 0.7 }
    })
    visit book_path(epub)
    within("section[aria-labelledby='bookmarks-heading']") { find("a[href*='reader?bookmark']", text: "Marked").click }

    expect(page).to have_css("[data-reader-target='stage'] foliate-view")
    expect(page).to have_css("[data-reader-target='chapter']", text: "Chapter 3")
  end

  it "bookmarks a PDF page and comes back to it" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
    sample_books.pdf(Pathname(library.path).join("guide.pdf"), title: "Guide", pages: 5)
    pdf = create(:book, library: library, relative_path: "guide.pdf", format: "pdf", status: "ready", title: "Guide")
    visit book_reader_path(pdf)
    expect(page).to have_css(".pdfViewer .page[data-loaded]")
    expect(page).to have_no_css("[data-reader-pdf-target='loading']:not([hidden])")

    find("[data-reader-pdf-target='container']").send_keys(:right, :right)
    expect(page).to have_field("Page", with: "3")
    toggle_button.click
    expect(page).to have_css("button[aria-label='Bookmark this page'][aria-pressed='true']")
    expect_bookmarks(1)
    expect(user.bookmarks.sole.label).to eq("Page 3")

    find("[data-reader-pdf-target='container']").send_keys(:left, :left)
    expect(page).to have_field("Page", with: "1")
    expect(page).to have_css("button[aria-label='Bookmark this page'][aria-pressed='false']")

    click_button "Bookmarks"
    within("dialog[open]") { find("a[href*='reader?bookmark']", text: "Page 3").click }
    expect(page).to have_field("Page", with: "3")

    visit book_path(pdf)
    expect(page).to have_css("section[aria-labelledby='bookmarks-heading'] li", text: "Page 3")
  end
end
