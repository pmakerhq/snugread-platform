require "rails_helper"

RSpec.describe "Reading progress", :library_roots, type: :system do
  let(:library) { create(:library, name: "Novels") }
  let(:user) { create(:user) }
  let!(:book) do
    sample_books.epub(Pathname(library.path).join("emma.epub"), title: "Emma", author: "Jane Austen", chapters: 3)
    create(:book, library: library, relative_path: "emma.epub", format: "epub", status: "ready", title: "Emma")
  end

  before { user }

  def sign_in
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    page.has_content?("Novels")
  end

  # The save is throttled (trailing, 5 seconds): wait for the final position, not just the first save.
  def wait_for_saved_percentage(minimum)
    page.document.synchronize(20) do
      raise Capybara::ExpectationNotMet, "progress not saved" unless user.reading_progresses.first&.percentage.to_f >= minimum
    end
  end

  def open_reader
    visit book_reader_path(book)
    expect(page).to have_css("[data-reader-target='stage'] foliate-view")
    expect(page).to have_no_css("[data-reader-target='loading']:not([hidden])")
  end

  def jump_to_chapter_3
    click_button "Table of contents"
    within("dialog.sr-drawer") { click_button "Chapter 3" }
    expect(page).to have_css("[data-reader-target='chapter']", text: "Chapter 3")
  end

  it "saves while reading, resumes after a reload and on another browser session, and shows the percentage on the book page" do # rubocop:disable RSpec/ExampleLength
    sign_in
    open_reader
    jump_to_chapter_3
    wait_for_saved_percentage(0.6)

    open_reader
    expect(page).to have_css("[data-reader-target='chapter']", text: "Chapter 3")

    using_session("second device") do
      sign_in
      open_reader
      expect(page).to have_css("[data-reader-target='chapter']", text: "Chapter 3")
    end

    visit book_path(book)
    expect(page).to have_css("a", text: /Continue reading \(\d+%\)/)
    expect(page).to have_css("[role='progressbar'][aria-valuenow]")
  end

  # Where the book, whose last chapter has many pages, opens for a saved position: the last locator the reader announces.
  def expect_resumed(locator, href:, progression:)
    sample_books.epub(Pathname(library.path).join("emma.epub"), title: "Emma", author: "Jane Austen", chapters: 3, text: "A long chapter. " * 1_500)
    create(:reading_progress, user: user, book: book, percentage: locator.dig("locations", "totalProgression"), locator: locator)
    sign_in
    page.driver.with_playwright_page do |playwright_page|
      playwright_page.add_init_script(script: "document.addEventListener('reader:relocate', event => window.opened = event.detail.locator)")
    end
    visit book_reader_path(book)
    page.document.synchronize(10) do
      opened = page.evaluate_script("window.opened")
      right = opened && opened["href"] == href && progression.cover?(opened.dig("locations", "progression"))
      raise Capybara::ExpectationNotMet, "opened at #{opened.inspect}" unless right
    end
  end

  # The whole-book fractions of these positions point at chapter 1: they must not be used.
  {
    "href and progression" => "OEBPS/chapter3.xhtml", "an href with a leading slash" => "/OEBPS/chapter3.xhtml",
    "a percent-encoded href" => "OEBPS/chapter%33.xhtml"
  }.each do |name, href|
    it "resumes from #{name} when the position has no CFI, as native clients save it" do
      expect_resumed({ "href" => href, "locations" => { "progression" => 0.6, "totalProgression" => 0.01 } }, href: "OEBPS/chapter3.xhtml", progression: 0.5..0.65)
    end
  end

  it "resumes at the very end of a chapter, not in the next one" do
    expect_resumed({ "href" => "OEBPS/chapter2.xhtml", "locations" => { "progression" => 1, "totalProgression" => 0.01 } }, href: "OEBPS/chapter2.xhtml", progression: 0..1)
  end

  it "resumes from the whole-book fraction when the href is unknown" do
    expect_resumed({ "href" => "OEBPS/Text/part0001.xhtml", "locations" => { "progression" => 0, "totalProgression" => 0.9 } }, href: "OEBPS/chapter3.xhtml", progression: 0.7..0.95)
  end

  it "saves a PDF page, resumes on it after a reload and continues from the book page" do # rubocop:disable RSpec/ExampleLength
    sample_books.pdf(Pathname(library.path).join("guide.pdf"), title: "Guide", pages: 5)
    pdf = create(:book, library: library, relative_path: "guide.pdf", format: "pdf", status: "ready", title: "Guide")
    sign_in
    visit book_reader_path(pdf)
    expect(page).to have_css(".pdfViewer .page[data-loaded]")
    expect(page).to have_no_css("[data-reader-pdf-target='loading']:not([hidden])")

    find("[data-reader-pdf-target='container']").send_keys(:right, :right, :right)
    expect(page).to have_field("Page", with: "4")
    wait_for_saved_percentage(0.6)

    visit book_reader_path(pdf)
    expect(page).to have_css(".pdfViewer .page[data-loaded]")
    expect(page).to have_field("Page", with: "4")

    visit book_path(pdf)
    expect(page).to have_css("a", text: /Continue reading \(\d+%\)/)
  end

  it "shows a discreet notice after three failed saves and keeps reading" do # rubocop:disable RSpec/ExampleLength
    sign_in
    open_reader
    # The first relocate is the controller's baseline and never saved: wait until the reader has announced it,
    # otherwise the first synthetic event below can be swallowed as the baseline (only 2 failures, no notice).
    expect(page).to have_css("[data-reader-target='chapter']", text: /\S/)
    page.execute_script(<<~JS)
      window.fetch = () => Promise.reject(new Error("offline"))
      Object.defineProperty(document, "visibilityState", { value: "hidden", configurable: true })
      const element = document.querySelector("[data-controller~=reading-progress]")
      for (let i = 1; i <= 3; i++) {
        const locations = { cfi: `epubcfi(/6/${i})`, totalProgression: i / 10 }
        element.dispatchEvent(new CustomEvent("reader:relocate", { bubbles: true, detail: { locator: { href: "x", locations } } }))
        document.dispatchEvent(new Event("visibilitychange"))
      }
    JS
    expect(page).to have_css("[data-reading-progress-target='error']", text: "Progress not saved")
  end
end
