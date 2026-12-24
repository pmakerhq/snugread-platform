require "rails_helper"

RSpec.describe "Listening and winding down", :library_roots, type: :system do
  let(:library) { create(:library, name: "Novels") }
  let!(:user) { create(:user) }
  let(:language) { "en" }
  let(:body) { "<p>#{"It goes on. " * 300}</p>" }
  let(:book) do
    sample_books.epub(Pathname(library.path).join("emma.epub"), title: "Emma", author: "Jane Austen", language:, extra_body: body)
    # 40 minutes at the average pace.
    create(:book, library:, relative_path: "emma.epub", format: "epub", status: "ready", title: "Emma", language:, word_count: 10_000)
  end

  before do
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    page.has_content?("Novels")
  end

  def open_reader
    visit book_reader_path(book)
    expect(page).to have_css("[data-reader-target='stage'] foliate-view")
    expect(page).to have_no_css("[data-reader-target='loading']:not([hidden])")
    expect(page).to have_text("% of book")
  end

  def listen
    open_reader
    find("header button[aria-label='Listen']").click
    expect(page).to have_button("Pause")
  end

  def go_to(id) = page.execute_script("const view = document.querySelector('foliate-view'); view.renderer.scrollToAnchor(view.renderer.getContents()[0].doc.getElementById('#{id}'))")
  def fraction = page.evaluate_script("document.querySelector('foliate-view').lastLocation.fraction")
  def press(key) = page.driver.with_playwright_page { _1.keyboard.press(key) }
  def dim = page.evaluate_script("Number(document.querySelector('.sr-dim').style.opacity)")
  # As if the device had slept.
  def later(minutes) = page.execute_script("const now = Date.now; Date.now = () => now() + #{minutes * 60_000}; document.dispatchEvent(new Event('visibilitychange'))")

  # What is drawn over the sentence: its lines, inside the page on screen.
  def band_visible?
    page.evaluate_script(<<~JS)
      (() => {
        const band = document.querySelector("foliate-view").renderer.getContents()[0].overlayer.element.querySelector("[data-sentence]")?.getBoundingClientRect()
        return Boolean(band && band.width > 0 && band.left >= 0 && band.right <= innerWidth)
      })()
    JS
  end

  # Waits for the first full sentence of the page on screen, whichever it is: where a page breaks depends on the fonts
  # of the machine. Before it, only the end of a sentence that started on the page before.
  def hear_first_of_page
    page.document.synchronize do
      heard, shown = page.evaluate_script("[ speech.current?.text, document.querySelector('foliate-view').lastLocation.range.toString().replace(/\\s+/g, ' ').trim() ]")
      before = shown.partition(heard || "nothing").first
      raise Capybara::ExpectationNotMet, "hears #{heard.inspect} on #{shown.first(200).inspect}" unless before != shown && before.count(".") <= 1
    end
  end

  describe "the voice" do
    before { with_voices }

    it "reads from the first full sentence of the page, marks it, turns the page and saves the place" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
      listen
      hear "Chapter 1"
      expect(spoken("voice")).to eq([ "Samantha" ])
      expect(band_visible?).to be(true)
      expect(page).to have_css("[data-reader-target='announcer'][aria-live='off']", visible: :all)

      page.execute_script("document.querySelector('foliate-view').next()")
      page.document.synchronize { raise Capybara::ExpectationNotMet unless spoken.size > 1 }
      hear_first_of_page
      start = fraction
      60.times { fraction > start ? break : end_sentence(5) }
      expect(fraction).to be > start
      expect(band_visible?).to be(true)
      page.document.synchronize { raise Capybara::ExpectationNotMet unless user.reading_progresses.find_by(book:)&.percentage.to_f.positive? }

      click_button "Pause"
      expect(page).to have_button("Play")
      expect(page.evaluate_script("speech.current")).to be_nil
      expect(page).to have_css("[data-reader-target='announcer'][aria-live='polite']", visible: :all)
      last = spoken.last
      click_button "Play"
      hear last

      click_button "Stop listening"
      expect(page).to have_no_button("Play")
      expect(page).to have_css("main:focus")
      expect(band_visible?).to be(false)
    end

    it "pauses on a search result, which is shown and not read, and ends no chapter" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
      listen
      hear "Chapter 1"
      open_tool "Sleep timer"
      click_button "End of chapter"
      expect(page).to have_no_css("dialog[open]")
      start = fraction
      press("/")
      fill_in "Search in this book", with: "chapter 3, paragraph 2"
      check "Include pages I haven’t read", allow_label_click: true
      find(".sr-result", match: :first).click
      expect(page).to have_no_css("dialog[open]")
      expect(page).to have_button("Play")
      expect(page).to have_css("[data-reader-target='chapter']", text: "Chapter 3")
      said = spoken.size
      sleep 1
      expect(spoken.size).to eq(said)
      expect(page).to have_no_text("Good place to stop")

      find(".sr-return button", text: "Back to").click
      page.document.synchronize { raise Capybara::ExpectationNotMet unless fraction == start }
      click_button "Play"
      hear "Chapter 1"
    end

    it "waits for a chapter that is still loading instead of skipping it" do
      open_reader
      # The very moment the page is empty: the frame of the chapter gets its address.
      page.execute_script(<<~JS)
        const { set, get } = Object.getOwnPropertyDescriptor(HTMLIFrameElement.prototype, "src")
        Object.defineProperty(HTMLIFrameElement.prototype, "src", { configurable: true, get, set(url) {
          set.call(this, url)
          Object.defineProperty(HTMLIFrameElement.prototype, "src", { configurable: true, get, set })
          document.querySelector("header button[aria-label='Listen']").click()
        } })
        document.querySelector("foliate-view").goTo("OEBPS/chapter2.xhtml")
      JS
      hear "Chapter 2"
      expect(spoken.uniq).to eq([ "Chapter 2" ])
    end

    it "goes on in the next chapter and stops at the end of the book" do
      open_reader
      page.execute_script("document.querySelector('foliate-view').goToFraction(0.99)")
      expect(page).to have_css("[data-reader-target='chapter']", text: "Chapter 3")
      press("l")
      expect(page).to have_button("Pause")
      40.times { page.execute_script("speech.end()") && sleep(0.03) }
      expect(page).to have_no_button("Pause")
    end

    it "moves by sentence with the buttons and the keyboard, and follows the page turned by hand" do # rubocop:disable RSpec/ExampleLength
      listen
      hear "Chapter 1"
      click_button "Next sentence"
      hear "Emma, chapter 1, paragraph 1."
      press("Shift+ArrowLeft")
      hear "Chapter 1"
      press("Shift+ArrowRight")
      hear "Emma, chapter 1, paragraph 1."

      press("l")
      expect(page).to have_button("Play")
      said = spoken.size
      press("ArrowRight")
      sleep 1
      expect(spoken.size).to eq(said)
      press("l")
      hear_first_of_page
      expect(spoken.last).not_to eq("Emma, chapter 1, paragraph 1.")
    end

    context "when a caption of the page before is wider than a phone" do
      let(:body) { %(<div style="width: 550px; text-align: center"><p id="caption">[<i>A drawing of the house by a friend.</i>]</p></div><p>#{"It goes on. " * 300}</p>) }

      it "starts on the page, not at the caption that runs over it" do
        page.driver.with_playwright_page { _1.viewport_size = { width: 390, height: 844 } }
        open_reader
        go_to("caption")
        page.execute_script("document.querySelector('foliate-view').next()")
        sleep 0.6 # The page turns.
        press("l")
        hear "It goes on."
        expect(band_visible?).to be(true)
        expect(spoken).to eq([ "It goes on." ])
      end
    end

    it "keeps the speed and the voice for this user on this device" do # rubocop:disable RSpec/ExampleLength
      listen
      click_button "Voice and speed"
      expect(page).to have_select("Voice", selected: "Samantha", options: %w[ Samantha Albert ] + [ "Cloud English" ])
      click_button "Faster"
      expect(page).to have_css("output", text: "1.15×")
      expect(page).to have_no_text("This is an online voice")
      select "Cloud English", from: "Voice"
      expect(page).to have_text("This is an online voice. Your browser sends the text it reads to the company that makes the voice.")
      click_button "Close listening options"
      expect(page).to have_css("footer", text: "Online voice")

      listen
      expect(page.evaluate_script("[ speech.spoken[0].voice, speech.spoken[0].rate ]")).to eq([ "Cloud English", 1.15 ])
      page.execute_script("speech.fail('network')")
      expect(page).to have_text("This online voice can't be reached. Choose another one, or check the connection.")
    end

    context "with what a voice should not say" do
      let(:body) do
        <<~HTML
          <p id="odd">Mr. Knightley came<sup><a href="#n1">1</a></sup> in. <span class="pagenum">[42]</span>He met J. R. Smith <a href="#n1">[2]</a> there. "Ah!" said he.</p>
          <pre>puts "code"</pre><p>* * *</p>
          <p xml:lang="fr">Il pleut
          sur la ville. Encore.</p>
          <p lang="en_US">A strange tag, 1<sup>st</sup> of its kind.</p>
          <aside xmlns:epub="http://www.idpf.org/2007/ops" epub:type="footnote" id="n1"><p>A note.</p></aside>
          <p>#{"This one is very long, it goes on and on; " * 12}and it ends.</p>
        HTML
      end

      it "leaves out notes, page numbers and code, and changes voice with the language" do # rubocop:disable RSpec/ExampleLength
        open_reader
        go_to("odd")
        press("l")
        expect(page).to have_button("Pause")
        # The page may start before the paragraph.
        end_sentence until spoken.last.start_with?("Mr.")
        from = spoken.size - 1
        end_sentence(8)
        said = spoken[from..]
        expect(said.first(6)).to eq([ "Mr. Knightley came in.", "He met J. R. Smith there.", "\"Ah!\" said he.", "Il pleut sur la ville.", "Encore.", "A strange tag, 1st of its kind." ])
        expect(spoken("voice")[from, 6]).to eq(%w[ Samantha Samantha Samantha Thomas Thomas Samantha ])
        # Chrome cuts long utterances.
        expect(said.drop(6)).to all(have_attributes(size: be <= 200))
        expect(said.drop(6).join).to eq("#{"This one is very long, it goes on and on; " * 12}and it ends.")
      end
    end

    context "with a book in a language that has only an online voice" do
      let(:language) { "it" }

      it "asks before it sends anything" do
        open_reader
        find("header button[aria-label='Listen']").click
        expect(page).to have_text("This device has no voice of its own for this language (Italian). An online voice can read, but the text is sent to the company that makes it.")
        expect(spoken).to be_empty
        select "Nuage", from: "Voice"
        click_button "Close listening options"
        click_button "Play"
        hear "Chapter 1"
      end
    end

    context "with a book in a language without a voice" do
      let(:language) { "pl" }

      it "says so" do
        open_reader
        find("header button[aria-label='Listen']").click
        expect(page).to have_text("This device has no voice for this language (Polish).")
        expect(page).to have_no_select("Voice")
      end
    end
  end

  it "does not offer to listen where the browser cannot speak" do
    page.driver.with_playwright_page { _1.context.add_init_script(script: "delete Window.prototype.speechSynthesis; delete window.speechSynthesis") }
    open_reader
    expect(page).to have_no_css("button", text: "Listen", visible: :all)
    expect(page).to have_no_css("button[aria-label='Listen']", visible: :all)
  end

  describe "the time left in the chapter" do
    # A second chapter in the middle of the first file.
    let(:body) { "#{"<p>It goes on.</p>" * 100}<h2 id=\"second\">Second</h2>#{"<p>It goes on.</p>" * 100}" }

    before do
      Zip::File.open(book.absolute_path.to_s) do |zip|
        nav = zip.read("OEBPS/nav.xhtml").force_encoding("UTF-8")
        zip.get_output_stream("OEBPS/nav.xhtml") { _1 << nav.sub("</li>", "</li><li><a href=\"chapter1.xhtml#second\">Second</a></li>") }
      end
    end

    def minutes_left = page.find("[data-controller='reader-pace']").text[/(\d+) min left in chapter/, 1].to_i

    it "follows the reader's own pace, up to the next entry of the contents" do # rubocop:disable RSpec/ExampleLength
      open_reader
      average = minutes_left
      go_to("second")
      expect(page).to have_css("[data-reader-target='chapter']", text: "Second")
      second = minutes_left
      expect(average).to be_between(second, second * 3)

      # Twice as slow.
      create(:reading_session, user:, book:, progress_delta: 0.3, started_at: 5.hours.ago, ended_at: 5.hours.ago + 24.minutes)
      open_reader
      go_to("second")
      expect(minutes_left).to be_within(1).of(second * 2)
    end
  end

  describe "the sleep timer" do
    def set_timer(choice)
      open_tool "Sleep timer"
      click_button choice
      expect(page).to have_no_css("dialog[open]")
    end

    it "dims in the last five minutes, then offers the bookmark; one tap keeps reading" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
      open_reader
      set_timer "15 minutes"
      expect(page).to have_css("footer [data-sleep-chip]", text: "15 min")
      expect(dim).to eq(0)
      later(12.5)
      expect(page).to have_css("footer [data-sleep-chip]", text: "3 min")
      expect(dim).to be_within(0.01).of(0.1)
      later(300)
      expect(page).to have_css("h2", text: "Good place to stop")
      expect(dim).to eq(0.2)
      expect(page).to have_no_css("[data-sleep-chip]")
      within(".sr-rest") { click_button "Bookmark this page" }
      expect(page).to have_text("Page bookmarked")
      page.document.synchronize { raise Capybara::ExpectationNotMet unless user.bookmarks.count == 1 }
      click_button "Keep reading"
      expect(page).to have_no_text("Good place to stop")
      expect(dim).to eq(0)
    end

    it "ends with the chapter when the page is turned, and starts again when the reader jumps" do # rubocop:disable RSpec/ExampleLength
      open_reader
      set_timer "End of chapter"
      page.execute_script("document.querySelector('foliate-view').goTo('OEBPS/chapter2.xhtml')")
      expect(page).to have_css("[data-reader-target='chapter']", text: "Chapter 2")
      expect(page).to have_no_text("Good place to stop")
      until page.has_css?("[data-reader-target='chapter']", text: "Chapter 3", wait: 0.6)
        expect(page).to have_no_text("Good place to stop", wait: 0)
        press("PageDown")
      end
      expect(page).to have_text("Good place to stop")
      sleep 0.6 # The engine ignores a key while the page turns.
      press("PageDown")
      expect(page).to have_no_text("Good place to stop")
    end

    it "can be turned off, and has no chapter to end in a PDF or a comic" do # rubocop:disable RSpec/ExampleLength
      open_reader
      set_timer "30 minutes"
      open_tool "Sleep timer"
      expect(page).to have_text("Stops in 30 min")
      click_button "Turn off"
      expect(page).to have_no_css("[data-sleep-chip]")

      sample_books.cbz(Pathname(library.path).join("saga.cbz"))
      visit book_reader_path(create(:book, library:, relative_path: "saga.cbz", format: "cbz", status: "ready", title: "Saga", checksum: SecureRandom.hex(32)))
      expect(page).to have_css(".sr-comic__page[data-state='loaded']")
      open_tool "Sleep timer"
      expect(page).to have_no_button("End of chapter")
      click_button "15 minutes"
      expect(page).to have_no_css("dialog[open]")
      expect(page).to have_css("[data-sleep-chip]", text: "15 min")
      later(16)
      expect(page).to have_text("Good place to stop")
      find(".sr-comic__stage").send_keys(:right)
      expect(page).to have_no_text("Good place to stop")
    end

    describe "with the voice" do
      before { with_voices }

      it "lowers it, lets it end its sentence, and goes on from there" do # rubocop:disable RSpec/ExampleLength
        listen
        hear "Chapter 1"
        set_timer "15 minutes"
        later(14.5)
        end_sentence
        expect(spoken("volume").last).to be_within(0.05).of(0.5)
        later(1)
        expect(page).to have_no_text("Good place to stop", wait: 0.5)
        page.execute_script("speech.end()")
        expect(page).to have_text("Good place to stop")
        expect(page).to have_button("Play")
        click_button "Keep listening"
        hear "The quick brown fox jumps over the lazy dog."
        expect(spoken("volume").last).to eq(1)
      end

      it "stops before the first word of the next chapter" do
        open_reader
        page.execute_script("document.querySelector('foliate-view').goTo('OEBPS/chapter2.xhtml')")
        press("l")
        hear "Chapter 2"
        set_timer "End of chapter"
        page.execute_script("speech.end()") while page.has_no_text?("Good place to stop", wait: 0.05)
        expect(spoken).to include("Emma, chapter 2, paragraph 4.")
        expect(spoken).not_to include("Chapter 3")
        click_button "Keep listening"
        hear "Chapter 3"
      end
    end
  end
end
