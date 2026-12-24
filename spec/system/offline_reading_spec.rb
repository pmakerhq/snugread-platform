require "rails_helper"

RSpec.describe "Offline reading", :library_roots, type: :system do
  let(:library) { create(:library, name: "Novels") }
  let(:user) { create(:user) }
  let(:epub) do
    sample_books.epub(file_path("emma.epub"), title: "Emma", author: "Jane Austen", chapters: 3)
    create(:book, library:, relative_path: "emma.epub", format: "epub", status: "ready", title: "Emma", created_at: 1.week.ago)
  end
  let(:pdf) do
    sample_books.pdf(file_path("guide.pdf"), title: "Guide", pages: 5)
    create(:book, library:, relative_path: "guide.pdf", format: "pdf", status: "ready", title: "Guide", created_at: 1.week.ago)
  end
  let(:comic) do
    build_cbz(file_path("saga.cbz"), entries: (1..5).to_h { [ format("page%02d.png", _1), comic_page(_1) ] })
    create(:book, library:, relative_path: "saga.cbz", format: "cbz", status: "ready", title: "Saga", checksum: SecureRandom.hex(32), created_at: 1.week.ago)
  end

  before do
    allow(Comics::Archive).to receive(:cache_root).and_return(Pathname(Dir.mktmpdir("comics-cache")))
    library
    sign_in_to_keep(user)
  end

  def file_path(name) = Pathname(library.path).join(name)

  def select_text(length = 12)
    page.execute_script(<<~JS, length)
      const { doc } = document.querySelector("foliate-view").renderer.getContents()[0]
      const node = doc.createTreeWalker(doc.body, NodeFilter.SHOW_TEXT, { acceptNode: n => n.textContent.trim().length > 20 ? 1 : 3 }).nextNode()
      const range = doc.createRange()
      range.setStart(node, 0)
      range.setEnd(node, arguments[0])
      doc.getSelection().removeAllRanges()
      doc.getSelection().addRange(range)
    JS
  end

  def expect_epub_open
    expect(page).to have_css("[data-reader-target='stage'] foliate-view")
    expect(page).to have_no_css("[data-reader-target='loading']:not([hidden])")
  end

  def jump_to_chapter_3
    click_button "Table of contents"
    within("dialog.sr-drawer") { click_button "Chapter 3" }
    expect(page).to have_css("[data-reader-target='chapter']", text: "Chapter 3")
  end

  it "reads an EPUB aloud and stops for the night without network" do # rubocop:disable RSpec/ExampleLength
    with_voices
    epub.update!(word_count: 10_000)
    keep_on_this_device(epub)
    go_offline
    navigate book_reader_path(epub)
    expect_epub_open
    expect(page).to have_css("[data-controller='reader-pace']", text: "min left in chapter")
    find("header button[aria-label='Listen']").click
    hear "Chapter 1"
    end_sentence
    hear "Emma, chapter 1, paragraph 1."

    open_tool "Sleep timer"
    click_button "15 minutes"
    expect(page).to have_no_css("dialog[open]")
    page.execute_script("const now = Date.now; Date.now = () => now() + 16 * 60_000; speech.end()")
    expect(page).to have_css("h2", text: "Good place to stop")
    click_button "Keep listening"
    hear "The quick brown fox jumps over the lazy dog."
  end

  it "reads, highlights and bookmarks an EPUB without network, and sends it all with its time" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
    keep_on_this_device(epub)
    go_offline
    cut_at = Time.current
    navigate book_reader_path(epub)
    expect_epub_open
    jump_to_chapter_3
    expect(page).to have_css("[data-reading-progress-target='offline']", text: "Offline, saved here", wait: 15)

    select_text
    within(".sr-hl-popover") do
      click_button "Green highlight"
      click_button "Add note"
      fill_in "Note", with: "On the train"
      click_button "Save note"
    end
    expect(page).to have_css(".sr-hl-popover button", text: "Edit note")
    find("[data-reader-target='chapter']").click
    click_button "Bookmark this page"
    expect(page).to have_css("[data-reader-bookmark-target='button'][aria-pressed='true']")

    eventually { expect(waiting_changes).to eq(3) }

    # Everything is still there when the book opens again, still without network.
    navigate book_reader_path(epub)
    expect_epub_open
    expect(page).to have_css("[data-reader-target='chapter']", text: "Chapter 3")
    expect(page).to have_css("[data-reader-bookmark-target='button'][aria-pressed='true']")
    open_tool "Notes and highlights"
    expect(page).to have_css(".sr-annot", text: "On the train")
    expect(page).to have_css(".sr-annot", text: "Waiting to be sent")
    expect(user.reading_progresses).to be_none

    back_at = Time.current
    go_online
    eventually do
      expect(user.reading_progresses.sole).to have_attributes(percentage: be >= 0.6, read_at: be_between(cut_at.floor, back_at))
      expect(user.annotations.sole).to have_attributes(color: "green", note: "On the train", created_at: be_between(cut_at.floor, back_at))
      expect(user.bookmarks.sole.created_at).to be_between(cut_at.floor, back_at)
    end
    # Its words are its anchor for the other readers, like those of a highlight made online (0004).
    expect(user.annotations.sole.locator).to include("href" => "OEBPS/chapter3.xhtml", "locations" => include("progression" => be_a(Numeric)),
                                                     "text" => { "before" => end_with("Chapter 3\n"), "highlight" => user.annotations.sole.text, "after" => have_attributes(length: 200) })
    expect(user.reading_sessions.sole.ended_at).to be_between(cut_at.floor, back_at)
    expect(page).to have_css(".sr-annot", text: "On the train")
    expect(page).to have_no_css(".sr-annot", text: "Waiting to be sent")
  end

  it "resumes from the position of a native client, which has no CFI, as it does online" do
    create(:reading_progress, user:, book: epub, percentage: 0.01, device_name: "Phone",
      locator: { "href" => "OEBPS/chapter3.xhtml", "locations" => { "progression" => 0, "totalProgression" => 0.01 } })
    keep_on_this_device(epub)
    go_offline
    navigate book_reader_path(epub)
    expect_epub_open
    expect(page).to have_css("[data-reader-target='chapter']", text: "Chapter 3")
  end

  it "opens a PDF kept on the device and resumes where it was read without network" do
    keep_on_this_device(pdf)
    go_offline
    navigate book_reader_path(pdf)
    expect(page).to have_css(".pdfViewer .page[data-loaded]")
    click_button "Last page"
    expect(page).to have_field("Page", with: "5")
    expect(page).to have_css("[data-reading-progress-target='offline']", text: "Offline, saved here", wait: 15)
    navigate book_reader_path(pdf)
    expect(page).to have_field("Page", with: "5")

    go_online
    eventually { expect(user.reading_progresses.sole.locator.dig("locations", "position")).to eq(5) }
  end

  it "opens a comic kept on the device with all its pages" do
    keep_on_this_device(comic)
    go_offline
    navigate book_reader_path(comic)
    expect(page).to have_css(".sr-comic__page[data-state='loaded']")
    click_button "Last page"
    expect(page).to have_css(".sr-comic__page[data-state='loaded'] img, img.sr-comic__page[data-state='loaded']", minimum: 1)
    expect(page).to have_no_css(".sr-comic__broken")
    navigate root_path

    go_online
    eventually { expect(user.reading_progresses.sole.locator.dig("locations", "position")).to eq(5) }
  end

  it "opens the app on the kept books without network, and removes one" do
    keep_on_this_device(epub)
    keep_on_this_device(pdf)
    go_offline
    navigate root_path

    expect(page).to have_css("h1", text: "On this device")
    expect(page).to have_css(".sr-banner", text: "You're offline")
    expect(page).to have_link("Read", href: book_reader_path(pdf)).or have_link("Read", href: book_reader_path(epub))
    expect(page).to have_css(".sr-row", count: 1)
    within(".sr-row") { find("[data-remove]").click }
    expect(page).to have_no_css(".sr-row")
    eventually { expect(kept_caches.size).to eq(1) }
  end

  it "goes on with an interrupted download, and never calls it kept before the end" do # rubocop:disable RSpec/ExampleLength
    OfflineHelpers::ServerDown.active = %r{/pages/[45]\z}
    visit book_path(comic)
    find_button("Keep on this device").send_keys(:enter)
    expect(page).to have_css(".sr-pill", text: "Waiting for the network", wait: 30)
    expect(page).to have_no_css(".sr-pill", text: "On this device")
    expect(page).to have_css("button:focus", text: "Cancel")
    go_offline
    navigate book_reader_path(comic)
    expect(page).to have_css("h1", text: "You're offline")

    go_online
    navigate book_path(comic)
    expect(page).to have_css(".sr-pill", text: "On this device", wait: 30)
    go_offline
    navigate book_reader_path(comic)
    click_button "Last page"
    expect(page).to have_css(".sr-comic__page[data-state='loaded']")
    expect(page).to have_no_css(".sr-comic__broken")
  end

  it "replaces the copy of a book whose file changed on the server" do
    keep_on_this_device(pdf)
    before = kept_caches
    sample_books.pdf(file_path("guide.pdf"), title: "Guide", pages: 9)
    visit kept_books_path
    eventually { expect(kept_caches.sole).not_to eq(before.sole) }
    go_offline
    navigate book_reader_path(pdf)
    expect(page).to have_css("[data-reader-pdf-target='count']", text: "9")
  end

  it "offers the position read on another device meanwhile, and never loses either" do # rubocop:disable RSpec/ExampleLength
    keep_on_this_device(pdf)
    go_offline
    navigate book_reader_path(pdf)
    click_button "Next page"
    expect(page).to have_css("[data-reading-progress-target='offline']", text: "Offline", wait: 15)
    travel_to(1.minute.from_now) do
      ReadingProgress.save_for!(user:, book: pdf, locator: { "locations" => { "position" => 4, "totalProgression" => 0.8 } }, percentage: 0.8, device_name: "Safari on iOS")
    end
    go_online

    expect(page).to have_css(".sr-toast", text: "You also read this on Safari on iOS", wait: 20)
    expect(user.reading_progresses.sole.locator.dig("locations", "position")).to eq(4)
    click_button "Go to page 4"
    expect(page).to have_field("Page", with: "4")
    expect(page).to have_no_css(".sr-toast")
  end

  it "keeps what was read when the session has ended, and asks to sign in" do
    keep_on_this_device(pdf)
    go_offline
    navigate book_reader_path(pdf)
    click_button "Next page"
    expect(page).to have_css("[data-reading-progress-target='offline']", text: "Offline", wait: 15)
    user.sessions.destroy_all
    go_online

    expect(page).to have_css(".sr-toast", text: "Sign in to sync your reading", wait: 20)
    expect(user.reading_progresses).to be_none
    within(".sr-toast") { click_link "Sign in" }
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    expect(page).to have_field("Page", with: "2")
    eventually { expect(user.reading_progresses.sole.locator.dig("locations", "position")).to eq(2) }
  end

  it "finds the highlight of a native client, which has no CFI, by its words without network" do
    create(:annotation, user:, book: epub, text: "Emma, chapter 3, paragraph 2.",
      locator: { "href" => "OEBPS/chapter3.xhtml", "locations" => { "progression" => 0.2 }, "text" => { "highlight" => nil } })
    keep_on_this_device(epub)
    go_offline
    navigate book_reader_path(epub)
    expect_epub_open
    open_tool "Notes and highlights"
    find(".sr-annot__link", text: "Emma, chapter 3, paragraph 2.").click
    expect(page).to have_css("[data-reader-target='chapter']", text: "Chapter 3")
  end

  it "opens an old link to a highlight, by its CFI, at the last position of this device" do
    visit book_reader_path(epub)
    expect_epub_open
    allow(ReadingProgress).to receive(:save_for!).and_raise(ActiveRecord::RecordInvalid)
    jump_to_chapter_3
    visit book_reader_path(epub, cfi: "epubcfi(/6/2!/4/2,/1:0,/1:3)")
    expect(page).to have_css("[data-reader-target='chapter']", text: "Chapter 3")
  end

  it "removes what was kept on sign-out" do
    keep_on_this_device(pdf)
    expect(kept_caches).not_to be_empty
    find_by_id("account_menu_button").click
    click_button "Sign out"

    expect(page).to have_button("Sign in")
    eventually { expect(kept_caches).to be_empty }
    go_offline
    navigate root_path
    expect(page).to have_css("h1", text: "You're offline")
  end

  it "warns before a sign-out that would lose something, and refuses it without network" do # rubocop:disable RSpec/ExampleLength
    keep_on_this_device(pdf)
    allow(ReadingProgress).to receive(:save_for!).and_raise(ActiveRecord::RecordInvalid)
    visit book_reader_path(pdf)
    click_button "Next page"
    expect(page).to have_css("[data-reading-progress-target='error']", text: "Progress not saved", wait: 30)
    visit root_path
    find_by_id("account_menu_button").click
    click_button "Sign out"
    within("#sign_out_dialog") do
      expect(page).to have_text("1 change made on this device has not reached the server yet")
      click_button "Stay signed in"
    end
    expect(user.sessions).to exist

    go_offline
    find_by_id("account_menu_button").click
    click_button "Sign out"
    within("#sign_out_dialog") { expect(page).to have_text("Signing out needs the network") }
    expect(kept_caches).not_to be_empty
  end

  it "shows nothing of one user to the next one, and keeps their unsent reading for them" do # rubocop:disable RSpec/ExampleLength
    keep_on_this_device(pdf)
    go_offline
    navigate book_reader_path(pdf)
    click_button "Next page"
    expect(page).to have_css("[data-reading-progress-target='offline']", text: "Offline", wait: 15)
    user.sessions.destroy_all
    go_online
    other = create(:user)
    sign_in_to_keep(other)
    visit kept_books_path
    expect(page).to have_text("No books on this device yet")
    expect(page).to have_no_text("waits for the network")
    eventually { expect(kept_caches).to be_empty }
    expect(ReadingProgress.count).to eq(0)

    other.sessions.destroy_all
    sign_in_to_keep(user)
    eventually { expect(user.reading_progresses.sole.locator.dig("locations", "position")).to eq(2) }
  end

  it "keeps the next volume at 80% of the current one" do
    series = Series.create!(name: "Saga")
    comic.update!(series:, series_position: 1)
    pdf.update!(series:, series_position: 2)
    visit kept_books_path
    keep_on_this_device(comic)
    visit kept_books_path
    find("[role=switch]", text: "Keep the next volume of a series").click
    visit book_reader_path(comic)
    expect(page).to have_css(".sr-comic__page[data-state='loaded']")
    click_button "Last page"
    eventually(30) { expect(user.reading_progresses.sole.percentage).to be >= 0.8 }

    visit kept_books_path
    expect(page).to have_css("[data-book='#{pdf.id}']", text: "Guide", wait: 30)
  end

  describe "the story so far and the characters, which the server makes" do
    before do
      read_until(user, novel, 2)
      user.reading_progresses.update_all(updated_at: 15.days.ago)
    end

    def novel = @novel ||= started_book(library:, created_at: 2.months.ago) # rubocop:disable RSpec/InstanceVariable

    it "keeps the reminder for the day the reader is back online, and opens the panels when the network returns" do # rubocop:disable RSpec/ExampleLength
      keep_on_this_device(novel)
      go_offline
      navigate book_reader_path(novel)
      expect_epub_open
      expect(page).to have_no_css(".sr-toast")

      open_tool "Characters"
      within("#characters_panel") do
        expect(page).to have_text("You're offline")
        click_button "Close Characters"
      end
      open_tool "Story so far"
      within("#story_panel") do
        expect(page).to have_text("You're offline")
        expect(page).to have_css("[role=status]", text: "You're offline", visible: :all)
        go_online
        expect(page).to have_text("Where you stopped", wait: 15)
        expect(page).to have_no_text("You're offline")
      end

      visit book_reader_path(novel)
      expect(page).to have_css(".sr-toast", text: "Need a reminder?")
    end

    it "opens the name that was asked for once the network is back" do
      visit book_reader_path(novel)
      expect_epub_open
      open_tool "Characters"
      within("#characters_panel") do
        expect(page).to have_link("Mr. Bennet")
        go_offline
        click_link "Mr. Bennet"
        expect(page).to have_css("p:focus", text: "You're offline")
        go_online
        expect(page).to have_css("h3:focus", text: "Mr. Bennet", wait: 15)
      end
    end
  end

  it "notices a book that left the library, and still opens it" do
    keep_on_this_device(epub)
    epub.update!(status: "missing")
    visit kept_books_path
    navigate book_reader_path(epub)
    expect_epub_open
  end
end
