require "rails_helper"

RSpec.describe "Reader tools", :library_roots, type: :system do
  let(:library) { create(:library, name: "Novels") }
  let(:root) { Pathname(library.path) }
  let!(:user) { create(:user) }
  let(:epub) do
    sample_books.epub(root.join("emma.epub"), title: "Emma", author: "Jane Austen",
                                              extra_body: "<p>Wrapped by\n   the file, ex\u00ADact</p><p>Second<br/>line</p>")
    create(:book, library:, relative_path: "emma.epub", format: "epub", status: "ready", title: "Emma")
  end

  before do
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    page.has_content?("Novels")
  end

  def open_epub
    visit book_reader_path(epub)
    expect(page).to have_css("[data-reader-target='stage'] foliate-view")
    expect(page).to have_no_css("[data-reader-target='loading']:not([hidden])")
  end

  def tool_names
    click_button "Tools"
    # `all` checks each row in turn: wait for the sheet, or the first ones are still hidden.
    find("#reader_tools[open]").all("li").map(&:text)
  end

  # Selects the two last paragraphs of the first chapter, as a mouse selection would.
  def select_last_paragraphs
    page.execute_script(<<~JS)
      const { doc } = document.querySelector("foliate-view").renderer.getContents()[0]
      const [ first, last ] = [ ...doc.querySelectorAll("p") ].slice(-2)
      const range = doc.createRange()
      range.setStart(first, 0)
      range.setEnd(last, last.childNodes.length)
      doc.getSelection().removeAllRanges()
      doc.getSelection().addRange(range)
    JS
    expect(page).to have_css(".sr-hl-popover", visible: :visible)
  end

  it "opens one panel at a time and gives the focus back to the page" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
    open_epub
    expect(tool_names).to eq([ "Search in this book", "Listen", "Notes and highlights", "Bookmarks", "Sleep timer" ])
    within("#reader_tools") { click_button "Notes and highlights" }
    expect(page).to have_css("#annotations_panel[open]")
    expect(page).to have_no_css("#reader_tools[open]")

    page.driver.with_playwright_page { |playwright| playwright.keyboard.press("Escape") }
    expect(page).to have_no_css("dialog[open]")
    expect(page).to have_css("main:focus")

    page.execute_script("document.querySelector('main').dispatchEvent(new CustomEvent('reader:open-panel', { bubbles: true, detail: { panel: 'bookmarks_panel' } }))")
    expect(page).to have_css("#bookmarks_panel[open]")
    click_button "Close bookmarks"
    expect(page).to have_css("main:focus")

    click_button "Display settings"
    click_button "Close display settings"
    expect(page).to have_css("main:focus")
  end

  it "closes the selection popover when a panel opens" do
    open_epub
    select_last_paragraphs
    find("button[aria-label='Tools']").send_keys(:enter)
    expect(page).to have_css("#reader_tools[open]")
    expect(page).to have_no_css(".sr-hl-popover", visible: :visible)
  end

  it "announces the selection and copies its text, without the clipboard API too" do # rubocop:disable RSpec/ExampleLength
    open_epub
    page.execute_script(<<~JS)
      addEventListener("reader:selection", ({ detail }) => window.selection_ = { keys: Object.keys(detail).sort(), index: detail.index, text: detail.text })
      Object.defineProperty(navigator, "clipboard", { value: { writeText: async text => { window.copied_ = text } }, configurable: true })
    JS
    select_last_paragraphs
    passage = "Wrapped by the file, exact\n\nSecond\nline"
    expect(page.evaluate_script("window.selection_")).to eq("keys" => %w[ doc index range text ], "index" => 0, "text" => passage)

    click_button "Copy text"
    expect(page).to have_button("Copied")
    expect(page.evaluate_script("window.copied_")).to eq(passage)

    # Plain HTTP on a home network: no clipboard API.
    page.execute_script(<<~JS)
      Object.defineProperty(navigator, "clipboard", { value: undefined, configurable: true })
      addEventListener("copy", event => window.command_ = event.clipboardData.getData("text/plain"))
    JS
    select_last_paragraphs
    click_button "Copied"
    page.document.synchronize { raise Capybara::ExpectationNotMet unless page.evaluate_script("window.command_") == passage }
  end

  it "lists only what a PDF and a comic support" do # rubocop:disable RSpec/ExampleLength
    sample_books.pdf(root.join("guide.pdf"), title: "Guide")
    visit book_reader_path(create(:book, library:, relative_path: "guide.pdf", format: "pdf", status: "ready", title: "Guide"))
    expect(page).to have_no_css("[data-reader-pdf-target='loading']:not([hidden])")
    expect(tool_names).to eq([ "Search in this book", "Bookmarks", "Sleep timer" ])

    sample_books.cbz(root.join("saga.cbz"))
    visit book_reader_path(create(:book, library:, relative_path: "saga.cbz", format: "cbz", status: "ready", title: "Saga", checksum: SecureRandom.hex(32)))
    expect(page).to have_css(".sr-comic__page[data-state='loaded']")
    expect(tool_names).to eq([ "Bookmarks", "Sleep timer" ])
    click_button "Close tools"
    find(".sr-comic__stage:focus").send_keys(:right)
    expect(page).to have_css(".sr-comic__counter", text: "2 / 3")
  end

  it "fits a phone: title, contents, bookmark, display settings and Tools" do # rubocop:disable RSpec/ExampleLength
    page.driver.resize_window_to(page.driver.current_window_handle, 390, 844)
    open_epub
    layout = page.evaluate_script(<<~JS)
      (() => {
        const header = document.querySelector("header")
        const controls = [ ...header.querySelectorAll("a, button") ].filter(e => e.offsetParent && !e.closest("dialog"))
        return { overflow: document.documentElement.scrollWidth - innerWidth, title: header.querySelector("p").offsetWidth, controls: controls.map(e => e.offsetWidth) }
      })()
    JS
    expect(layout["overflow"]).to eq(0)
    expect(layout["controls"]).to eq([ 44 ] * 5)
    expect(layout["title"]).to be >= 120
  end
end
