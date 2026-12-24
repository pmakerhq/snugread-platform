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

  def swipe(distance)
    page.execute_script(<<~JS, distance)
      const stage = document.querySelector(".sr-comic__stage")
      const touch = x => ({ bubbles: true, changedTouches: [ new Touch({ identifier: 1, target: stage, clientX: x, clientY: 300 }) ] })
      stage.dispatchEvent(new TouchEvent("touchstart", touch(500)))
      stage.dispatchEvent(new TouchEvent("touchend", touch(500 + arguments[0])))
    JS
  end

  # Opens the panel, picks a value and goes back to the page.
  def choose_layout(label)
    in_layout_panel { find("label", text: label, exact_text: true).click }
  end

  def toggle_shift
    in_layout_panel { find("[role='switch']").click }
  end

  def in_layout_panel(&)
    click_button "Page layout"
    within("dialog[open]", &)
    find("dialog[open]").send_keys(:escape)
    expect(page).to have_no_css("dialog[open]")
  end

  def next_spreads(*labels)
    labels.each do |label|
      find(".sr-comic__stage").send_keys(:right)
      expect(page).to have_css(".sr-comic__counter", text: /\A#{label} \//)
    end
  end

  def record_locators
    page.driver.with_playwright_page do |playwright_page|
      playwright_page.add_init_script(script: "window.locators = []; document.addEventListener('reader:relocate', event => window.locators.push(event.detail.locator))")
    end
  end

  def left_of(selector) = page.evaluate_script("document.querySelector(#{selector.to_json}).getBoundingClientRect().left")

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

  it "scrolls without gaps, keeps few images loaded and reports each page" do # rubocop:disable RSpec/ExampleLength
    pages = (1..40).to_h { [ format("page%02d.png", _1), comic_page(_1, width: 60, height: 90) ] }
    book = comic("cbz", entries: pages)
    open_reader(book)
    page.execute_script("window.__locators = []; document.addEventListener('reader:relocate', e => window.__locators.push(e.detail.locator))")

    choose_layout "Scroll"
    expect(page).to have_css(".sr-comic[data-mode='scroll']")
    expect(page.evaluate_script(<<~JS)).to eq([ 0, true ])
      (() => {
        const pages = [ ...document.querySelectorAll(".sr-comic__page") ]
        const gaps = pages.slice(1).filter((figure, i) => Math.abs(figure.getBoundingClientRect().top - pages[i].getBoundingClientRect().bottom) > 0.01)
        return [ gaps.length, document.querySelectorAll(".sr-comic__img[src]").length < 10 ]
      })()
    JS

    find(".sr-comic__stage").send_keys(:end)
    expect(page).to have_css(".sr-comic__counter", text: "40 / 40")
    expect(page).to have_css(".sr-comic__page[data-number='40'][data-state='loaded']")
    locator = page.evaluate_script("window.__locators.at(-1)")
    expect(locator["locations"]).to include("position" => 40, "totalProgression" => 1)
    expect(locator["href"]).to eq("page40.png")
  end

  it "keeps the place inside a long page across layouts, sizes and visits" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
    book = comic("cbz", entries: (1..6).to_h { [ "page#{_1}.png", comic_page(_1, width: 40, height: 160) ] })
    ComicSetting.save_for!(user:, book:, layout: "scroll")
    open_reader(book)
    top = -> { page.evaluate_script("Math.round(document.querySelector('.sr-comic__stage').scrollTop)") }
    page.execute_script("document.querySelector('.sr-comic__stage').scrollTop = 8000")
    expect(page).to have_css(".sr-comic__counter", text: "3 / 6")
    page.document.synchronize(10) do
      locations = user.reading_progresses.find_by(book:)&.locator&.fetch("locations")
      raise Capybara::ExpectationNotMet, "progress not saved: #{locations}" unless locations&.fetch("position") == 3 && locations["progression"].positive?
    end

    choose_layout "One page"
    expect(page).to have_css(".sr-comic__counter", text: "3 / 6")
    choose_layout "Scroll"
    expect(top.call).to be_within(2).of(8000)

    page.current_window.resize_to(600, 900)
    expect(page).to have_css(".sr-comic__counter", text: "3 / 6")
    page.current_window.resize_to(1440, 900)
    page.document.synchronize(5) { raise Capybara::ExpectationNotMet, top.call.to_s unless top.call.between?(7998, 8002) }

    open_reader(book)
    expect(page).to have_css(".sr-comic__counter", text: "3 / 6")
    expect(top.call).to be_within(2).of(8000)
  end

  it "changes the fit" do
    open_reader(comic("cbz"))
    choose_layout "Full width"
    expect(page).to have_css(".sr-comic[data-fit='width']")
    choose_layout "Whole page"
    expect(page).to have_css(".sr-comic[data-fit='height']")
  end

  it "reads from right to left when the file says so: keys, taps, slider and buttons" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
    open_reader(comic("cbz", entries: entries(5), info: comic_info("<Manga>YesAndRightToLeft</Manga>")))

    find(".sr-comic__stage").send_keys(:left)
    expect(page).to have_css(".sr-comic__counter", text: "2 / 5")
    find(".sr-comic__stage").send_keys(:right)
    expect(page).to have_css(".sr-comic__counter", text: "1 / 5")
    find(".sr-comic__stage").send_keys(:space)
    expect(page).to have_css(".sr-comic__counter", text: "2 / 5")
    tap_stage(0.1)
    expect(page).to have_css(".sr-comic__counter", text: "3 / 5")
    tap_stage(0.9)
    expect(page).to have_css(".sr-comic__counter", text: "2 / 5")
    swipe(200)
    expect(page).to have_css(".sr-comic__counter", text: "3 / 5")
    swipe(-200)
    expect(page).to have_css(".sr-comic__counter", text: "2 / 5")
    click_button "Next page"
    expect(page).to have_css(".sr-comic__counter", text: "3 / 5")
    find("#comic-page").send_keys(:left)
    expect(page).to have_css(".sr-comic__counter", text: "4 / 5")
    expect(left_of("button[aria-label='Next page']")).to be < left_of("button[aria-label='Previous page']")
  end

  it "pairs the pages, with the cover alone, wide pages whole and a shift for a bad cut" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
    wide = { "page05.png" => comic_page(5, width: 60) }
    book = comic("cbz", entries: entries(9).merge(wide))
    open_reader(book)
    choose_layout "Two pages"
    expect(page).to have_css(".sr-comic__counter", text: "1 / 9")

    next_spreads("2–3", "4", "5", "6–7", "8–9")
    expect(page).to have_css("[aria-live='polite']", text: "Pages 8 and 9 of 9", visible: :all)
    expect(page).to have_button("Next page", disabled: true)
    expect(left_of("[data-number='8']")).to be < left_of("[data-number='9']")
    page.document.synchronize(10) { raise Capybara::ExpectationNotMet, "not finished" unless user.reading_progresses.find_by(book:)&.percentage == 1 }

    find(".sr-comic__stage").send_keys(:home, :right)
    expect(page).to have_css(".sr-comic__counter", text: "2–3 / 9")
    toggle_shift
    expect(page).to have_css(".sr-comic__counter", text: "2 / 9")
    next_spreads("3–4", "5", "6–7")
    expect(ComicSetting.find_by(book:).standalone_pages).to eq([ 2 ])

    open_reader(book)
    expect(page).to have_css(".sr-comic[data-mode='double']")
    find(".sr-comic__stage").send_keys(:home, :right)
    toggle_shift
    expect(page).to have_css(".sr-comic__counter", text: "2–3 / 9")
  end

  it "puts the first page of a pair on the right in a manga, and shows one page on an upright screen" do # rubocop:disable RSpec/ExampleLength
    open_reader(comic("cbz", entries: entries(5)))
    choose_layout "Two pages"
    choose_layout "Right to left"
    find(".sr-comic__stage").send_keys(:left)
    expect(page).to have_css(".sr-comic__counter", text: "2–3 / 5")
    expect(left_of("[data-number='2']")).to be > left_of("[data-number='3']")
    expect(all(".sr-comic__img").pluck(:alt)).to eq([ "Page 2 of 5", "Page 3 of 5" ])

    page.current_window.resize_to(390, 844)
    expect(page).to have_css(".sr-comic__counter", text: "2 / 5")
    click_button "Page layout"
    expect(page).to have_text("Two pages show when the screen is wider than it is tall")
  end

  # docs/decisions/0001-web-reader.md, 4.3: [ totalProgression, position ] at each step, from the first page to the last.
  {
    "one page at a time" => [ { layout: "single" }, 5, [ [ 0, 1 ], [ 0.25, 2 ], [ 0.5, 3 ], [ 0.75, 4 ], [ 1, 5 ] ] ],
    "two pages at a time" => [ { layout: "double" }, 5, [ [ 0, 1 ], [ 0.5, 2 ], [ 1, 4 ] ] ],
    "two pages at a time, from right to left" => [ { layout: "double", direction: "rtl" }, 5, [ [ 0, 1 ], [ 0.5, 2 ], [ 1, 4 ] ] ],
    "a strip" => [ { layout: "scroll" }, 3, [ [ 0, 1 ], [ 0.5, 2 ], [ 1, 3 ] ] ],
    "a single page" => [ { layout: "single" }, 1, [ [ 0, 1 ] ] ],
    "a single page as a strip" => [ { layout: "scroll" }, 1, [ [ 0, 1 ] ] ]
  }.each do |name, (settings, count, places)|
    it "announces the place of the last page shown: #{name}" do # rubocop:disable RSpec/ExampleLength
      book = comic("cbz", entries: entries(count))
      ComicSetting.save_for!(user:, book:, **settings)
      record_locators
      open_reader(book)
      (places.size - 1).times { click_button "Next page" }
      expect(page).to have_button("Next page", disabled: true)

      page.document.synchronize(5) do
        announced = page.evaluate_script("window.locators.map(({ locations }) => [ locations.totalProgression, locations.position ])").uniq
        raise Capybara::ExpectationNotMet, "announced #{announced}" unless announced == places
      end
    end
  end

  it "shows a bookmark set on either page of a pair" do
    book = comic("cbz", entries: entries(5))
    ComicSetting.save_for!(user:, book:, layout: "double")
    user.bookmarks.create!(book:, locator: { href: "page03.png", locations: { position: 3 } })
    open_reader(book)
    find(".sr-comic__stage").send_keys(:right)
    expect(page).to have_css("button[aria-label='Bookmark this page'][aria-pressed='true']")
  end

  it "remembers the choices for the series" do
    book = comic("cbz", entries: entries(3))
    book.update!(series: Series.create!(name: "Saga"))
    open_reader(book)
    choose_layout "Right to left"
    page.document.synchronize(5) { raise Capybara::ExpectationNotMet, "not saved" unless ComicSetting.find_by(series: book.series)&.direction == "rtl" }

    open_reader(book)
    find(".sr-comic__stage").send_keys(:left)
    expect(page).to have_css(".sr-comic__counter", text: "2 / 3")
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

    open_tool "Bookmarks"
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
