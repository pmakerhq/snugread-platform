require "rails_helper"

RSpec.describe "PDF reader", :library_roots, type: :system do
  let(:library) { create(:library, name: "Documents") }
  let(:root) { Pathname(library.path) }

  def pdf_book(path = "guide.pdf", **options)
    sample_books.pdf(root.join(path), title: "Guide", **options)
    create(:book, library: library, relative_path: path, format: "pdf", status: "ready", title: "Guide")
  end

  def sign_in
    user = create(:user)
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    page.has_content?("Documents")
  end

  def open_reader(book)
    visit book_path(book)
    click_link "Read"
    expect(page).to have_css(".pdfViewer .page[data-loaded]")
    expect(page).to have_no_css("[data-reader-pdf-target='loading']:not([hidden])")
  end

  def current_page = find("#pdf-page").value.to_i

  before { sign_in }

  it "opens a PDF, announces the page and moves with the keyboard, the buttons and the page input" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
    open_reader(pdf_book(pages: 5))
    expect(page).to have_css("[aria-live='polite']", text: "Page 1 of 5", visible: :all)
    expect(page).to have_button("Previous page", disabled: true)

    find("[data-reader-pdf-target='container']").send_keys(:right, :right)
    expect(page).to have_css("[aria-live='polite']", text: "Page 3 of 5", visible: :all)
    expect(current_page).to eq(3)

    click_button "Last page"
    expect(page).to have_field("Page", with: "5")
    expect(page).to have_button("Next page", disabled: true)

    click_button "First page"
    expect(page).to have_field("Page", with: "1")

    fill_in "Page", with: "4"
    find("#pdf-page").send_keys(:enter)
    expect(page).to have_field("Page", with: "4")

    fill_in "Page", with: "99"
    find("#pdf-page").send_keys(:enter)
    expect(page).to have_field("Page", with: "5")

    fill_in "Page", with: "abc"
    find("#pdf-page").send_keys(:enter)
    expect(page).to have_field("Page", with: "5")
  end

  it "zooms in steps, keeps the zoom while turning pages and resets with 0" do # rubocop:disable RSpec/ExampleLength
    open_reader(pdf_book(pages: 3))
    zoom = find("#pdf-zoom")
    initial = zoom.value

    click_button "Zoom in"
    expect(page).to have_no_select("Zoom", selected: "Fit page")
    stepped = find("#pdf-zoom").value
    expect(stepped).not_to eq(initial)

    find("[data-reader-pdf-target='container']").send_keys(:right)
    expect(page).to have_field("Page", with: "2")
    expect(find("#pdf-zoom").value).to eq(stepped)

    find("[data-reader-pdf-target='container']").send_keys("0")
    expect(page).to have_select("Zoom", selected: "Fit page")

    select "400%", from: "Zoom"
    click_button "Zoom in"
    expect(page).to have_select("Zoom", selected: "400%")
  end

  it "renders a selectable text layer" do
    open_reader(pdf_book)
    expect(page).to have_css(".textLayer span", text: "Guide - page 1")
  end

  it "emits reader:relocate with the page as position" do # rubocop:disable RSpec/ExampleLength
    open_reader(pdf_book(pages: 5))
    page.execute_script("window.__locators = []; document.addEventListener('reader:relocate', e => window.__locators.push(e.detail.locator))")
    find("[data-reader-pdf-target='container']").send_keys(:end)
    expect(page).to have_field("Page", with: "5")

    locator = page.evaluate_script("window.__locators.at(-1)")
    expect(locator).to include("href" => "publication.pdf", "type" => "application/pdf")
    expect(locator["locations"]).to include("position" => 5, "totalProgression" => 1, "fragments" => [ "page=5" ])
  end

  it "switches to single page mode" do
    open_reader(pdf_book(pages: 3))
    click_button "Single page"
    expect(page).to have_css("button[aria-label='Single page'][aria-pressed='true']")
    click_button "Next page"
    expect(page).to have_field("Page", with: "2")
  end

  it "hides the table of contents button when the PDF has no outline" do
    open_reader(pdf_book)
    expect(page).to have_no_button("Table of contents")
  end

  it "lists the outline and jumps to an entry" do # rubocop:disable RSpec/ExampleLength
    sample_books.pdf(root.join("outlined.pdf"), title: "Guide", pages: 4, outline: [ [ "Start", 1 ], [ "Ending", 4 ] ])
    book = create(:book, library: library, relative_path: "outlined.pdf", format: "pdf", status: "ready", title: "Guide")
    open_reader(book)

    click_button "Table of contents"
    within("dialog.sr-drawer") { click_button "Ending" }
    expect(page).to have_field("Page", with: "4")
  end

  it "shows an error panel with a download link for a corrupted PDF" do
    root.join("broken.pdf").binwrite("%PDF-1.4\nnot really a pdf")
    book = create(:book, library: library, relative_path: "broken.pdf", format: "pdf", status: "ready", title: "Broken")

    visit book_reader_path(book)

    expect(page).to have_css("[data-reader-pdf-target='error']:not([hidden])", text: "This PDF could not be opened")
    expect(page).to have_link("Download file", href: download_book_path(book))
    expect(page).to have_no_css("[data-reader-pdf-target='loading']:not([hidden])")
  end

  it "says the PDF is password protected, with a download link" do
    book = pdf_book("locked.pdf", encrypted: true)

    visit book_reader_path(book)

    expect(page).to have_css("[data-reader-pdf-target='error']:not([hidden])", text: "This PDF is password protected")
    expect(page).to have_link("Download file", href: download_book_path(book))
  end
end
