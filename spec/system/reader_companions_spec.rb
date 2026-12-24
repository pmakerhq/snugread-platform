require "rails_helper"

RSpec.describe "Reading companions", :dictionaries, :library_roots, type: :system do
  let(:library) { create(:library, name: "Novels") }
  let!(:user) { create(:user) }
  let(:filler) { "<p>#{"The tide went out slowly that evening. " * 40}</p>" * 6 }
  let(:chapters) do
    [ %(<h1>One</h1><p>The first Lantern was lit.</p>#{filler}),
      %(<h1>Two</h1><p>Caf\u00e9 lanterns<br/>burned.</p>#{filler}),
      %(<h1>Three</h1><p>The last lantern went out.</p>#{filler}) ]
  end
  let(:book) do
    documents = chapters.each_with_index.to_h { |body, at| [ "c#{at + 1}", body ] }
    nav = %(<nav xmlns:epub="http://www.idpf.org/2007/ops" epub:type="toc"><ol>#{documents.keys.map { %(<li><a href="#{_1}.xhtml">Chapter #{_1}</a></li>) }.join}</ol></nav>)
    items = documents.keys.map { %(<item id="#{_1}" href="#{_1}.xhtml" media-type="application/xhtml+xml"/>) }.join
    build_epub(Pathname(library.path).join("lighthouse.epub"), metadata: "<dc:title>The Lighthouse</dc:title>",
      manifest: %(#{items}<item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/></manifest><spine>#{documents.keys.map { %(<itemref idref="#{_1}"/>) }.join}</spine><manifest>),
      entries: documents.merge("nav" => nav).to_h { |id, body| [ "OEBPS/#{id}.xhtml", chapter(body) ] })
    koreader_book(library, "lighthouse.epub", title: "The Lighthouse", language: "en")
  end

  before do
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    page.has_content?("Novels")
  end

  def open_book
    visit book_reader_path(book)
    expect(page).to have_css("[data-reader-target='stage'] foliate-view")
    expect(page).to have_no_css("[data-reader-target='loading']:not([hidden])")
  end

  def open_kept_book
    keep_on_this_device(book)
    go_offline
    navigate book_reader_path(book)
    expect(page).to have_css("[data-reader-target='stage'] foliate-view")
    expect(page).to have_no_css("[data-reader-target='loading']:not([hidden])")
  end

  def press(key) = page.driver.with_playwright_page { _1.keyboard.press(key) }
  def percent = find("[data-reader-target='percent']").text.to_i
  # The position the reader opened at is not saved: only the ones they turned to.
  def turn_a_page
    press("ArrowRight")
    eventually { progress }
  end

  def progress = ReadingProgress.find_by(user:, book:)
  def eventually(&check) = page.document.synchronize { check.call or raise Capybara::ExpectationNotMet }

  # In the page shown by the reader.
  def in_page(script) = page.evaluate_script("(doc => { #{script} })(document.querySelector('foliate-view').renderer.getContents()[0].doc)")

  def select_text(text)
    in_page(<<~JS)
      const walker = doc.createTreeWalker(doc.body, NodeFilter.SHOW_TEXT)
      while (walker.nextNode()) {
        const at = walker.currentNode.data.indexOf(#{text.to_json})
        if (at < 0) continue
        const range = doc.createRange()
        range.setStart(walker.currentNode, at)
        range.setEnd(walker.currentNode, at + #{text.length})
        doc.getSelection().removeAllRanges()
        doc.getSelection().addRange(range)
        return true
      }
    JS
    expect(page).to have_css(".sr-hl-popover", visible: :visible)
  end

  describe "search" do
    def search_for(query, whole: false)
      fill_in "Search in this book", with: query
      check "Include pages I haven’t read", allow_label_click: true if whole
      expect(page).to have_no_button("Stop")
    end

    it "stops at the page the reader reached, until they ask for the whole book" do # rubocop:disable RSpec/ExampleLength
      open_book
      press("/")
      search_for("LANTERN")
      expect(page).to have_css(".sr-results", count: 1)
      expect(page).to have_css(".sr-result mark", text: "Lantern", count: 1)
      expect(find("#search_panel")).to have_no_text(/ahead|3 matches/i)

      search_for("LANTERN", whole: true)
      expect(page).to have_text("3 matches")
      expect(page).to have_css(".sr-results__chapter", text: /Chapter c\d/, count: 3)

      search_for("cafe lanterns burned")
      expect(page).to have_css(".sr-result mark", text: "Caf\u00e9 lanterns burned")
    end

    it "opens a result without moving the reading position, and goes back" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
      open_book
      turn_a_page
      start = percent
      saved = progress.locator

      press("ControlOrMeta+f")
      search_for("last lantern", whole: true)
      find(".sr-result").click
      expect(page).to have_no_css("dialog[open]")
      expect(page).to have_button("Back to #{start}%")
      expect(percent).to be > start
      visit book_path(book)
      expect(progress.locator).to eq(saved)

      open_book
      expect(percent).to eq(start)
      press("/")
      search_for("last lantern", whole: true)
      find(".sr-result").click
      click_button "Results"
      expect(page).to have_css("#search_panel[open] .sr-result[aria-current]")
      press("Escape")
      click_button "Back to #{start}%"
      expect(page).to have_css("[data-reader-target='percent']", text: /\A#{start}\z/)
      expect(page).to have_no_button("Results")
    end

    it "opens a result without touching the position of a native client, which has no CFI, and goes back to it" do # rubocop:disable RSpec/ExampleLength
      native = { "href" => "OEBPS/c2.xhtml", "locations" => { "progression" => 0.5, "totalProgression" => 0.01 } }
      create(:reading_progress, user:, book:, percentage: 0.01, locator: native)
      open_book
      start = percent
      expect(start).to be > 33

      press("/")
      search_for("last lantern", whole: true)
      find(".sr-result").click
      expect(page).to have_button("Back to #{start}%")
      visit book_path(book) # leaving saves what is pending
      expect(progress.locator).to eq(native)

      open_book
      press("/")
      search_for("last lantern", whole: true)
      find(".sr-result").click
      click_button "Back to #{start}%"
      expect(page).to have_css("[data-reader-target='percent']", text: /\A#{start}\z/)
    end

    it "keeps the way back closed once refused" do
      open_book
      press("/")
      search_for("last lantern", whole: true)
      find(".sr-result").click
      click_button "Stay here"
      page.driver.resize_window_to(page.driver.current_window_handle, 900, 700)
      expect(page).to have_css("[data-reader-target='chapter']", text: "Chapter c3")
      sleep 0.5 # The page is laid out again.
      expect(page).to have_no_button("Results")
    end

    it "saves the position again once the reader reads on from a result" do
      open_book
      turn_a_page
      press("/")
      search_for("last lantern", whole: true)
      find(".sr-result").click
      expect(page).to have_button("Results")
      press("ArrowRight")
      eventually { progress.reload.percentage > 0.6 }
    end

    it "says when nothing was found, and offers the pages not read" do
      open_book
      press("/")
      search_for("last lantern")
      expect(page).to have_text("No match in the pages you have read")
      click_button "Search the whole book"
      expect(page).to have_css(".sr-result", count: 1)
      search_for("xylophone")
      expect(page).to have_text("No match").and have_no_text("pages you have read")
    end

    it "offers no limit once the book is read" do
      ReadStatus.create!(user:, book:, status: "read")
      open_book
      press("/")
      search_for("lantern")
      expect(page).to have_no_field("Include pages I haven’t read", visible: :all)
      expect(page).to have_text("3 matches")
    end

    it "searches a PDF" do
      sample_books.pdf(Pathname(library.path).join("guide.pdf"), title: "Guide")
      guide = create(:book, library:, relative_path: "guide.pdf", format: "pdf", status: "ready", title: "Guide")
      visit book_reader_path(guide)
      expect(page).to have_no_css("[data-reader-pdf-target='loading']:not([hidden])")
      press("/")
      search_for("guide", whole: true)
      expect(page).to have_css(".sr-result", text: "p. 1")
    end
  end

  describe "notes" do
    let(:chapters) do
      [ <<~HTML, "<h1>Notes</h1><p id='n2'><a href='c1.xhtml#r2'>[2]</a> An old note.</p><p>Its second paragraph.</p><p id='n3'>[3] Another note.</p>" ]
        <h1>One</h1><p>A typed one<a id="r1" role="doc-noteref" href="#n1">a</a>, an old one<sup><a id="r2" href="c2.xhtml#n2">2</a></sup>,
        <a id="plain" href="c2.xhtml">the notes</a> and <a id="chapter" href="c2.xhtml">2</a>.</p>
        <aside id="n1" role="doc-footnote"><p>The typed note, <img src="x" onerror="parent.hacked = true" alt=""/><script>parent.hacked = true</script>with <em>words</em>.</p><p><a href="#r1">Back</a></p></aside>
      HTML
    end

    def follow(id) = in_page("doc.getElementById('#{id}').focus(); doc.getElementById('#{id}').click()")
    def note = page.evaluate_script("document.querySelector('.sr-note iframe')?.contentDocument.body.innerText.replace(/\\s+/g, ' ').trim()")

    it "opens typed notes and notes that only look like it, and gives the focus back" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
      open_book
      follow("r1")
      expect(page).to have_css(".sr-note", text: "Note a")
      expect(note).to eq("The typed note, with words. Back")
      expect(page.evaluate_script("window.hacked")).to be_nil
      press("Escape")
      expect(page).to have_no_css(".sr-note")
      expect(in_page("return doc.activeElement.id")).to eq("r1")

      follow("r2")
      expect(page).to have_css(".sr-note", text: "Note 2")
      expect(note).to eq("[2] An old note. Its second paragraph.")
      page.execute_script("document.querySelector('.sr-note iframe').contentDocument.querySelector('a').click()")
      expect(page).to have_no_css(".sr-note")
      expect(page).to have_no_button("Results")
    end

    it "goes to the note and back" do
      open_book
      follow("r2")
      click_button "Go to note"
      expect(page).to have_no_css(".sr-note")
      expect(page).to have_css("[data-reader-target='chapter'], header", text: "The Lighthouse")
      click_button "Back to"
      eventually { in_page("return Boolean(doc.getElementById('r2'))") }
    end

    it "opens notes of a kept book without network" do
      open_kept_book
      follow("r2")
      expect(page).to have_css(".sr-note", text: "Note 2")
      expect(note).to eq("[2] An old note. Its second paragraph.")
    end

    %w[ plain chapter ].each do |id|
      it "follows the #{id} link, which is no note" do
        open_book
        follow(id)
        eventually { in_page("return Boolean(doc.getElementById('n2'))") }
        expect(page).to have_no_css(".sr-note")
      end
    end
  end

  describe "share quote" do
    before do
      page.driver.with_playwright_page { _1.context.grant_permissions(%w[ clipboard-read clipboard-write ]) }
      open_book
      select_text("The first Lantern")
      click_button "Share quote"
    end

    it "downloads the passage as an image" do
      expect(page).to have_css("#quote_panel canvas[role='img'][aria-label*='The first Lantern']")
      expect(page).to have_no_button("Share image")
      page.driver.with_playwright_page do |playwright|
        download = playwright.expect_download { playwright.get_by_role("button", name: "Download image").click }
        expect(download.suggested_filename).to eq("quote-the-lighthouse.png")
        expect(Vips::Image.new_from_file(download.path.to_s).size).to eq([ 1200, 1200 ])
      end
    end

    it "copies the passage as text with its source" do
      click_button "Copy as text"
      expect(page).to have_css("#quote_panel [role='status']", text: "Copied")
      expect(page.driver.with_playwright_page { _1.evaluate("navigator.clipboard.readText()") }).to eq("The first Lantern\n\nThe Lighthouse")
    end
  end

  describe "look up" do
    it "shows what the dictionary says, and another word on request" do # rubocop:disable RSpec/ExampleLength
      build_stardict(dictionaries_root.join("en/harbour/harbour.ifo"), { "lantern" => "A lamp in a case.", "tide" => "The rise and fall of the sea." }, name: "Harbour")
      perform_enqueued_jobs { Dictionaries.prepare }
      open_book
      select_text("Lantern")
      click_button "Look up"
      within("#dictionary_panel") do
        expect(page).to have_text("A lamp in a case.").and have_text("Harbour")
        fill_in "Word to look up", with: "tides"
        click_button "Look up"
        expect(page).to have_text("The rise and fall of the sea.")
        fill_in "Word to look up", with: "xylophone"
        click_button "Look up"
        expect(page).to have_text("No entry for")
      end
      press("Escape")
      select_text("The tide went out slowly that evening")
      expect(page).to have_button("Share quote").and have_no_button("Look up")
    end

    it "is not offered without a dictionary" do
      open_book
      select_text("Lantern")
      expect(page).to have_button("Share quote").and have_no_button("Look up")
    end
  end

  describe "on a kept book without network" do
    before do
      build_stardict(dictionaries_root.join("en/harbour/harbour.ifo"), { "lantern" => "A lamp in a case." }, name: "Harbour")
      perform_enqueued_jobs { Dictionaries.prepare }
      attach_cover(book, color: [ 10, 200, 30 ])
      open_kept_book
    end

    it "searches, opens a result and goes back" do
      press("/")
      fill_in "Search in this book", with: "lantern"
      check "Include pages I haven’t read", allow_label_click: true
      expect(page).to have_text("3 matches")
      all(".sr-result").last.click
      expect(page).to have_button("Results")
      click_button "Back to"
      expect(page).to have_no_button("Results")
    end

    it "draws the kept cover in the image of a quote" do
      select_text("The first Lantern")
      click_button "Share quote"
      expect(page).to have_css("#quote_panel canvas[role='img'][aria-label*='The first Lantern']")
      eventually do
        colors = page.evaluate_script(<<~JS)
          (canvas => [...canvas.getContext("2d").getImageData(0, canvas.height - 200, 200, 60).data])(document.querySelector("#quote_panel canvas"))
        JS
        colors.each_slice(4).any? { |red, green, blue| green > 180 && red < 40 && blue < 60 }
      end
    end

    it "says that the dictionary needs the network, and answers by itself when it is back" do
      select_text("Lantern")
      click_button "Look up"
      within("#dictionary_panel") do
        expect(page).to have_text("You're offline")
        click_button "Try again"
        expect(page).to have_field("Word to look up", with: "Lantern", focused: true)
        expect(page).to have_text("You're offline")
        go_online
        expect(page).to have_text("A lamp in a case.", wait: 15)
        expect(page).to have_no_text("You're offline")
      end
    end
  end
end
