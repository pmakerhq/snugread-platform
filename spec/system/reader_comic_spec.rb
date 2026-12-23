require "rails_helper"

RSpec.describe "Comic reader", :library_roots, type: :system do
  let(:library) { create(:library, name: "Comics") }
  let(:root) { Pathname(library.path) }
  let(:user) { create(:user) }
  let(:cache) { Pathname(Dir.mktmpdir("comics-cache")) }

  def comic(format, entries: nil, **options)
    path = "saga.#{format}"
    send("build_#{format}", root.join(path), entries:, **options)
    create(:book, library:, relative_path: path, format:, status: "ready", title: "Saga", checksum: SecureRandom.hex(32))
  end

  def sign_in
    user
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    page.has_content?("Comics")
  end

  def open_reader(book)
    visit book_reader_path(book)
    expect(page).to have_css(".sr-comic__page[data-state='loaded']")
  end

  def tap_stage(ratio)
    page.execute_script(<<~JS, ratio)
      const stage = document.querySelector(".sr-comic__stage"), box = stage.getBoundingClientRect()
      stage.dispatchEvent(new MouseEvent("click", { bubbles: true, clientX: box.left + box.width * arguments[0], clientY: box.top + 20 }))
    JS
  end

  def entries(count) = (1..count).to_h { [ format("page%02d.png", _1), comic_page(_1) ] }

  before do
    allow(Comics::Archive).to receive(:cache_root).and_return(cache)
    sign_in
  end

  after { FileUtils.rm_rf(cache) }

  %w[cbz cbr].each do |format|
    it "opens a #{format.upcase}, shows 1 / N and turns pages with the keyboard" do
      open_reader(comic(format, entries: entries(4)))

      expect(page).to have_css(".sr-comic__counter", text: "1 / 4")
      expect(page).to have_css("img[alt='Page 1 of 4']")
      find(".sr-comic__stage").send_keys(:right)
      expect(page).to have_css(".sr-comic__counter", text: "2 / 4")
      expect(page).to have_css("[aria-live='polite']", text: "Page 2 of 4", visible: :all)
      find(".sr-comic__stage").send_keys(:end)
      expect(page).to have_css(".sr-comic__counter", text: "4 / 4")
      expect(page).to have_button("Next page", disabled: true)
    end
  end

  it "has already requested the next two pages and the previous one" do
    open_reader(comic("cbz", entries: entries(6)))
    find(".sr-comic__stage").send_keys(:right)
    expect(page).to have_css(".sr-comic__counter", text: "2 / 6")

    # Resource timing lists a request only once its response has ended: wait for the preloads to land.
    page.document.synchronize(5) do
      urls = page.evaluate_script("performance.getEntriesByType('resource').map(e => new URL(e.name).pathname)")
      raise Capybara::ExpectationNotMet, "pages not preloaded: #{urls}" unless %w[1 3 4].all? { |n| urls.any? { |url| url.end_with?("/pages/#{n}") } }
    end
  end

  it "scrolls continuously, remembers the mode and reports each page" do # rubocop:disable RSpec/ExampleLength
    book = comic("cbz", entries: entries(5))
    open_reader(book)
    page.execute_script("window.__locators = []; document.addEventListener('reader:relocate', e => window.__locators.push(e.detail.locator))")

    click_button "Continuous scroll"
    expect(page).to have_css("button[aria-label='Continuous scroll'][aria-pressed='true']")
    expect(page).to have_css(".sr-comic[data-mode='continuous'][data-fit='width']")
    find(".sr-comic__stage").send_keys(:end)
    expect(page).to have_css(".sr-comic__counter", text: "5 / 5")
    expect(page).to have_css(".sr-comic__page[data-number='5'][data-state='loaded']")

    locator = page.evaluate_script("window.__locators.at(-1)")
    expect(locator["locations"]).to include("position" => 5, "totalProgression" => 1)
    expect(locator["href"]).to eq("page05.png")

    visit book_reader_path(book)
    expect(page).to have_css(".sr-comic[data-mode='continuous']")
  end

  it "toggles the fit" do
    open_reader(comic("cbz"))
    click_button "Fit width"
    expect(page).to have_css(".sr-comic[data-fit='width']")
    click_button "Fit width"
    expect(page).to have_css(".sr-comic[data-fit='height']")
  end

  it "jumps with the slider" do
    open_reader(comic("cbz", entries: entries(5)))
    find("#comic-page").set(3)
    expect(page).to have_css(".sr-comic__counter", text: "3 / 5")
  end

  it "turns pages from the side tap zones and hides the toolbar from the middle one" do
    open_reader(comic("cbz", entries: entries(3)))

    tap_stage(0.9)
    expect(page).to have_css(".sr-comic__counter", text: "2 / 3")
    tap_stage(0.1)
    expect(page).to have_css(".sr-comic__counter", text: "1 / 3")
    tap_stage(0.5)
    expect(page).to have_no_css(".sr-comic__controls")
    tap_stage(0.5)
    expect(page).to have_css(".sr-comic__controls")
  end

  it "shows a placeholder for a page that cannot be loaded, with a retry" do
    book = comic("cbz", entries: { "page1.png" => comic_page(1), "page2.png" => comic_page(2) })
    open_reader(book)
    page.execute_script("document.querySelector('.sr-comic__img').dispatchEvent(new Event('error'))")

    expect(page).to have_css(".sr-comic__broken", text: "Page 1 could not be loaded")
    click_button "Try again"
    expect(page).to have_css(".sr-comic__page[data-state='loaded']")
  end

  it "explains an empty archive" do
    visit book_reader_path(comic("cbz", entries: { "readme.txt" => "hi" }))
    expect(page).to have_css("[role='alert']", text: "No images found in this archive")
    expect(page).to have_link("Download file")
  end

  it "explains an encrypted archive" do
    visit book_reader_path(comic("cbr", encrypted: true))
    expect(page).to have_css("[role='alert']", text: "This archive is encrypted")
  end

  it "saves the page, resumes on it after a reload and continues from the book page" do # rubocop:disable RSpec/ExampleLength
    book = comic("cbz", entries: entries(5))
    open_reader(book)
    find(".sr-comic__stage").send_keys(:right, :right, :right)
    expect(page).to have_css(".sr-comic__counter", text: "4 / 5")
    page.document.synchronize(10) do
      progress = user.reading_progresses.find_by(book:)
      raise Capybara::ExpectationNotMet, "progress not saved" unless progress&.locator&.dig("locations", "position") == 4
    end
    expect(user.reading_progresses.find_by(book:)).to have_attributes(percentage: 0.75, locator: include("locations" => include("totalProgression" => 0.75)))

    visit book_reader_path(book)
    expect(page).to have_css(".sr-comic__counter", text: "4 / 5")
    expect(page).to have_css("img[alt='Page 4 of 5']")

    visit book_path(book)
    expect(page).to have_css("a", text: /Continue reading \(\d+%\)/)
  end

  it "opens a position saved with the former fraction (page / count) on its page" do
    book = comic("cbz", entries: entries(5))
    create(:reading_progress, user: user, book: book, percentage: 0.6,
      locator: { "href" => "page03.png", "locations" => { "progression" => 0, "totalProgression" => 0.6, "position" => 3 } })
    open_reader(book)
    expect(page).to have_css(".sr-comic__counter", text: "3 / 5")
  end

  it "bookmarks a page with the b key, comes back to it from the panel and from the deep link" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
    book = comic("cbz", entries: entries(5))
    open_reader(book)
    find(".sr-comic__stage").send_keys(:right, :right)
    expect(page).to have_css(".sr-comic__counter", text: "3 / 5")
    find(".sr-comic__stage").send_keys("b")
    expect(page).to have_css("button[aria-label='Bookmark this page'][aria-pressed='true']")
    page.document.synchronize(10) { raise Capybara::ExpectationNotMet, "no bookmark" unless user.bookmarks.count == 1 }
    bookmark = user.bookmarks.sole
    expect(bookmark.label).to eq("Page 3")

    find(".sr-comic__stage").send_keys(:home)
    expect(page).to have_css(".sr-comic__counter", text: "1 / 5")
    expect(page).to have_css("button[aria-label='Bookmark this page'][aria-pressed='false']")

    click_button "Bookmarks"
    within("dialog[open]") { find("a[href*='reader?bookmark']", text: "Page 3").click }
    expect(page).to have_css(".sr-comic__counter", text: "3 / 5")

    visit book_reader_path(book, bookmark: bookmark.id)
    expect(page).to have_css(".sr-comic__counter", text: "3 / 5")
  end

  it "offers the theme only in the display settings" do
    open_reader(comic("cbz"))
    click_button "Display settings"
    within("dialog[open]") do
      expect(page).to have_text("Theme")
      expect(page).to have_no_text("Margins")
    end
  end
end
