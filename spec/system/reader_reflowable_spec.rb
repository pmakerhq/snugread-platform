require "rails_helper"

RSpec.describe "Reflowable reader", :library_roots, type: :system do
  let(:library) { create(:library, name: "Novels") }
  let(:root) { Pathname(library.path) }

  def book_for(path, format:, **options)
    sample_books.public_send(format == "epub" ? :epub : :mobi, root.join(path), title: "Emma", **options)
    create(:book, library: library, relative_path: path, format: format, status: "ready", title: "Emma")
  end

  def sign_in
    user = create(:user)
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    page.has_content?("Novels")
  end

  def open_reader(book)
    visit book_path(book)
    click_link "Read"
    expect(page).to have_css("[data-reader-target='stage'] foliate-view")
    expect(page).to have_no_css("[data-reader-target='loading']:not([hidden])")
  end

  def percent = find("[data-reader-target='percent']").text.to_i

  # Uncaught exceptions and console errors of the page, collected from the next visit on.
  def page_errors
    errors = []
    page.driver.with_playwright_page do |browser_page|
      browser_page.on("pageerror", ->(error) { errors << error.message })
      browser_page.on("console", ->(message) { errors << message.text if message.type == "error" })
    end
    errors
  end

  before { sign_in }

  {
    "epub" => { path: "emma.epub", options: { author: "Jane Austen" } },
    "mobi" => { path: "emma.mobi", options: { chapters: 3 } },
    "azw3" => { path: "emma.azw3", options: { chapters: 3 } }
  }.each do |format, setup|
    it "opens a #{format} book, turns a page with the arrow key and jumps to a chapter from the table of contents" do # rubocop:disable RSpec/ExampleLength
      errors = page_errors
      open_reader(book_for(setup[:path], format: format, **setup[:options]))
      expect(page).to have_no_css("[data-reader-target='error']:not([hidden])")
      expect(page).to have_css("[data-reader-target='bar'][aria-valuenow]")

      start = percent
      find("[data-reader-target='stage']").send_keys(:right)
      expect(page).to have_no_css("[data-reader-target='percent']", text: /\A#{start}\z/)

      click_button "Table of contents"
      within "dialog.sr-drawer" do
        expect(page).to have_css("button.sr-drawer__item", count: 3)
        click_button "Chapter 3"
      end
      expect(page).to have_css("[data-reader-target='chapter']", text: "Chapter 3")
      expect(page).to have_no_css("dialog[open]")

      click_button "Table of contents"
      expect(page).to have_css("dialog.sr-drawer button[aria-current='location']", text: "Chapter 3")
      expect(errors).to be_empty
    end
  end

  it "turns pages with the edge buttons and the keyboard, and keeps the first page's previous button disabled" do # rubocop:disable RSpec/ExampleLength
    open_reader(book_for("emma.epub", format: "epub", author: "Jane Austen"))
    expect(page).to have_button("Previous page", disabled: true)
    start = percent

    find("[data-reader-target='stage']").send_keys(:end)
    expect(page).to have_css("[data-reader-target='percent']", text: "100")
    expect(page).to have_button("Next page", disabled: true)

    find("[data-reader-target='stage']").send_keys(:home)
    expect(page).to have_css("[data-reader-target='percent']", text: /\A#{start}\z/)
    expect(page).to have_button("Previous page", disabled: true)

    click_button "Next page"
    expect(page).to have_no_css("[data-reader-target='percent']", text: /\A#{start}\z/)
    expect(page).to have_button("Previous page", disabled: false)
  end

  it "emits reader:relocate with a Readium locator on each page turn" do # rubocop:disable RSpec/ExampleLength
    visit book_path(book_for("emma.epub", format: "epub", author: "Jane Austen"))
    click_link "Read"
    expect(page).to have_css("[data-reader-target='stage'] foliate-view")
    page.execute_script("window.__locators = []; document.addEventListener('reader:relocate', e => window.__locators.push(e.detail.locator))")
    find("[data-reader-target='stage']").send_keys(:end)
    expect(page).to have_css("[data-reader-target='percent']", text: "100")

    locator = page.evaluate_script("window.__locators.at(-1)")
    expect(locator).to include("href" => "OEBPS/chapter3.xhtml", "type" => "application/xhtml+xml")
    expect(locator["locations"]).to include("totalProgression" => 1).and include("cfi" => start_with("epubcfi("))
  end

  it "shows an error panel with a download link when the engine cannot open the file" do
    root.join("broken.epub").binwrite(Random.new(1).bytes(512))
    book = create(:book, library: library, relative_path: "broken.epub", format: "epub", status: "ready", title: "Broken")

    visit book_reader_path(book)

    expect(page).to have_css("[data-reader-target='error']:not([hidden])", text: "This book cannot be opened")
    expect(page).to have_link("Download file", href: download_book_path(book))
    expect(page).to have_link("Back to book")
    expect(page).to have_no_css("[data-reader-target='loading']:not([hidden])")
  end

  it "says the file is gone when it disappeared since the last scan" do
    book = book_for("gone.epub", format: "epub", author: "Jane Austen")
    FileUtils.rm(book.absolute_path)

    visit book_reader_path(book)

    expect(page).to have_css("[data-reader-target='error']:not([hidden])", text: "File not found. Ask an admin to rescan")
  end

  it "does not run scripts shipped inside a book" do # rubocop:disable RSpec/ExampleLength
    hostile = %(<script>window.parent.__pwned = "script"</script><img src="missing.png" onerror="window.parent.__pwned = 'onerror'">) +
              %(<img src="https://example.com/track.png" alt="">)
    book = book_for("evil.epub", format: "epub", author: "Mallory", extra_body: hostile)

    open_reader(book)
    find("[data-reader-target='stage']").send_keys(:right)

    expect(page.evaluate_script("window.__pwned")).to be_nil
  end
end
