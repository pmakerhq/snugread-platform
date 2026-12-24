require "rails_helper"

RSpec.describe "Book and audiobook, side by side", :library_roots, type: :system do
  include ActiveJob::TestHelper

  let!(:user) { create(:user) }
  let(:words) { "They walked by the river and talked of the weather. " * 8 }
  let(:book) { started_book([ "Chapter 1", "Chapter 2", "Chapter 3" ].index_with([ words ] * 5), title: "River Walks") }
  # MP3 files: the Chromium of the specs has no AAC.
  let(:audiobook) do
    folder = Pathname(book.library.path).join("River Walks")
    [ "Chapter 1", "Chapter 2", "Chapter 3" ].each { |name| mp3(folder.join("#{name}.mp3"), seconds: 100, title: name, album: "River Walks") }
    perform_enqueued_jobs(only: AudiobookAnalysisJob) { LibraryScanJob.perform_now(book.library) }
    Audiobook.sole.tap { |found| perform_enqueued_jobs(only: AudiobookAnalysisJob) { found.attach!(book) } }.reload
  end

  before do
    book
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    page.has_content?(book.library.name)
    page.driver.with_playwright_page { _1.context.add_init_script(script: "delete window.speechSynthesis; window.audios = []; window.Audio = class extends Audio { constructor(...given) { super(...given); audios.push(this) } }") }
  end

  def open_reader(book = self.book, **)
    visit book_reader_path(book, **)
    expect(page).to have_no_css("[data-reader-target='loading']:not([hidden])")
    expect(page).to have_text("% of book")
  end

  def listen
    find("header button[aria-label='Listen']").click
    expect(page).to have_button("Pause")
  end

  # Where the audio is, in the whole audiobook: files of 100 seconds.
  def time = page.evaluate_script("audios.filter(({ src }) => src).map(({ src, currentTime }) => currentTime + 100 * Number(src.match(/tracks\\/(\\d)/)?.[1] ?? 0)).at(-1) ?? 0")
  def section = page.evaluate_script("document.querySelector('foliate-view').renderer.getContents()[0].index")
  def fraction = page.evaluate_script("document.querySelector('foliate-view').lastLocation.fraction")

  # The engine ignores a turn while a page moves.
  def turn
    before = fraction
    page.document.synchronize do
      page.execute_script("document.querySelector('foliate-view').next()")
      sleep 0.4
      raise Capybara::ExpectationNotMet unless fraction > before
    end
  end

  def press(key) = page.driver.with_playwright_page { _1.keyboard.press(key) }
  def saved = user.reading_progresses.find_by(book:)&.locator&.dig("locations", "fragments")&.first.to_s.delete_prefix("t=").to_f

  # A place is saved every five seconds.
  def wait_until(what)
    page.document.synchronize(10) { yield || raise(Capybara::ExpectationNotMet, "#{what}: #{time}") }
  end

  def band? = page.evaluate_script("Boolean(document.querySelector('foliate-view').renderer.getContents()[0].overlayer?.element.querySelector('[data-sentence]'))")

  describe "an attached audiobook" do
    before { audiobook }

    it "turns the pages from its chapters, says the place is estimated, and keeps it" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
      open_reader
      listen
      wait_until("plays") { time > 0.3 }
      expect(page).to have_text("Estimated place")
      expect(band?).to be(false)

      click_button "Chapters and speed"
      within("#audiobook_options") do
        expect(page).to have_text("can be off by a page")
        expect(page).to have_css("[aria-current]", text: "Chapter 1")
        click_button "Chapter 2"
      end
      wait_until("chapter 2") { section == 1 && time > 100 }
      click_button "30 seconds forward"
      wait_until("forward") { time > 130 }
      click_button "15 seconds back"
      wait_until("back") { time < 130 }

      click_button "Pause"
      paused = time
      wait_until("saved") { (saved - paused).abs < 1 }
      expect(section).to eq(1)

      open_reader(listen: true)
      expect(section).to eq(1)
      click_button "Play"
      wait_until("goes on from there") { time.between?(paused, paused + 5) }
    end

    it "goes to the page the reader turned to, paused or not" do # rubocop:disable RSpec/ExampleLength
      open_reader
      listen
      wait_until("plays") { time > 0.3 }
      turn
      turned = fraction
      wait_until("follows the page") { time.between?(10, 90) }
      sleep 1
      expect(fraction).to eq(turned)
      expect(page).to have_button("Pause")

      press("l")
      expect(page).to have_button("Play")
      before = time
      turn
      wait_until("follows, paused") { saved > before + 5 }
      press("Shift+ArrowLeft")
      wait_until("15 seconds back") { saved < before + 40 }
      click_button "Close the player"
      expect(page).to have_no_button("Play")
      expect(page).to have_css("main:focus")
    end

    it "waits while a search result is shown, and keeps its place" do
      open_reader
      listen
      wait_until("plays") { time > 0.3 }
      page.execute_script("document.querySelector('[data-controller~=reader]').dispatchEvent(new CustomEvent('reader:peek', { detail: { target: { index: 2, anchor: () => 0 } } }))")
      wait_until("shows the third chapter") { section == 2 }
      expect(page).to have_button("Play")
      expect(user.reading_progresses.find_by(book:)&.percentage.to_f).to be < 0.5
      click_button "Play"
      wait_until("reads there") { time > 200 }
    end

    it "marks each sentence once they are known" do
      sentences = Audiobooks::SentenceMatch.sentences(book)
      times = sentences.each_with_index.map { |sentence, index| [ index * 2.5, sentence.start, sentence.end ] }
      AudiobookAlignment.create!(audiobook:, book:, status: :done, listened: 300, sentences: times)
      open_reader
      listen
      wait_until("marks") { band? }
      expect(page).to have_no_text("Estimated place")
      click_button "Chapters and speed"
      click_button "Chapter 2"
      wait_until("goes there") { section == 1 }
      wait_until("marks there") { band? }
    end

    it "stops with the sleep timer, and goes on" do
      open_reader
      listen
      click_button "Tools"
      click_button "Sleep timer"
      click_button "15 minutes"
      page.execute_script("const now = Date.now; Date.now = () => now() + 16 * 60000")
      expect(page).to have_text("Good place to stop")
      click_button "Keep listening"
      expect(page).to have_button("Pause")
    end

    it "says so when the audio cannot be loaded" do
      open_reader
      FileUtils.rm_rf(Pathname(book.library.path).join("River Walks"))
      find("header button[aria-label='Listen']").click
      within("#audiobook_options") { expect(page).to have_text("The audio can't be loaded") }
      expect(page).to have_css("#audiobook_options[open]")
    end
  end

  describe "a narrated EPUB" do
    let(:narrated) do
      path = Pathname(book.library.path).join("lamp.epub")
      narrated_epub(path, { "The lamp" => [ words ] * 3, "The boat" => [ words ] * 3 }, title: "The lamp", seconds: 3)
      create(:book, library: book.library, relative_path: "lamp.epub", format: "epub", status: "ready", title: "The lamp", language: "en")
    end

    it "plays its own voice, element by element, without any audiobook" do
      open_reader(narrated)
      listen
      wait_until("marks") { band? }
      expect(page).to have_no_text("Estimated place")
      click_button "Chapters and speed"
      within("#audiobook_options") { click_button "The boat" }
      wait_until("the boat") { section == 1 }
      expect(page).to have_button("Pause")
    end
  end
end
