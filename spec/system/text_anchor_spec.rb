require "rails_helper"

# Highlights are found by their words (docs/decisions/0004-text-anchor.md): what a native reader sends is drawn on
# the same words by the web reader, and what the web reader sends is the book's own text.
RSpec.describe "Text anchor of highlights", :library_roots, type: :system do
  let(:library) { create(:library, name: "Novels") }
  let(:user) { create(:user) }

  def epub_book(body = "", text: nil)
    sample_books.epub(Pathname(library.path).join("emma.epub"), title: "Emma", author: "Jane Austen", extra_body: body, text: text)
    create(:book, library: library, relative_path: "emma.epub", format: "epub", status: "ready", title: "Emma")
  end

  # One section for each page, in this order.
  def write_book(pages)
    build_epub(Pathname(library.path).join("emma.epub"), metadata: "<dc:title>Emma</dc:title>",
      manifest: %(#{pages.keys.map { %(<item id="#{_1}" href="#{_1}.xhtml" media-type="application/xhtml+xml"/>) }.join}</manifest><spine>#{pages.keys.map { %(<itemref idref="#{_1}"/>) }.join}</spine><manifest>),
      entries: pages.to_h { |id, body| [ "OEBPS/#{id}.xhtml", %(<html xmlns="http://www.w3.org/1999/xhtml"><head><title>T</title></head><body>#{body}</body></html>) ] })
  end

  def book_of(pages)
    write_book(pages)
    create(:book, library: library, relative_path: "emma.epub", format: "epub", status: "ready", title: "Emma")
  end

  # A highlight as native readers send it: no CFI, the selection as the system copies it.
  def native_highlight(highlight:, href: "OEBPS/chapter1.xhtml", before: nil, after: nil, progression: 0.5)
    create(:annotation, user: user, book: book, text: highlight,
      locator: { "href" => href, "type" => "application/xhtml+xml", "locations" => { "progression" => progression },
                 "text" => { "before" => before, "highlight" => highlight, "after" => after } })
  end

  def sign_in
    user
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    page.has_content?("Novels")
  end

  def open_reader(**)
    visit book_reader_path(book, **)
    expect(page).to have_css("[data-reader-target='stage'] foliate-view")
    expect(page).to have_no_css("[data-reader-target='loading']:not([hidden])")
  end

  # The words under each highlight drawn in the open section, by highlight id: asks the reader to draw them again.
  def drawn
    page.execute_script(<<~JS)
      const view = document.querySelector("foliate-view")
      window.drawn = {}
      window.listener ??= view.addEventListener("draw-annotation", ({ detail: { annotation, range } }) => {
        window.drawn[annotation.record.id] = [ range.toString(), range.startContainer.parentElement.id ]
      }) ?? true
      view.dispatchEvent(new CustomEvent("create-overlay", { detail: { index: view.renderer.getContents()[0].index } }))
    JS
    page.evaluate_script("window.drawn")
  end

  def expect_drawn(annotation, words, element: nil)
    page.document.synchronize(5) do
      actual = drawn[annotation.id.to_s]
      raise Capybara::ExpectationNotMet, "highlight #{annotation.id}: expected #{words.inspect}, drawn on #{actual.inspect}" unless actual == [ words, element.to_s ]
    end
  end

  # Selects an element and highlights it with the h shortcut.
  def highlight_element(id)
    page.execute_script(<<~JS, id)
      const { doc } = document.querySelector("foliate-view").renderer.getContents()[0]
      const range = doc.createRange()
      range.selectNodeContents(doc.getElementById(arguments[0]))
      doc.getSelection().removeAllRanges()
      doc.getSelection().addRange(range)
      doc.dispatchEvent(new KeyboardEvent("keydown", { key: "h", bubbles: true }))
    JS
    page.document.synchronize(5) { raise Capybara::ExpectationNotMet, "highlight not saved" if user.annotations.none? }
  end

  before { sign_in }

  # name => [ markup, quote as Readium copies it, words expected under the highlight ]
  {
    "the right one of repeated sentences" => [
      "<p>The bell rang. Nobody moved.</p><p id='it'>Later, the bell rang. Everyone left.</p><p>Then the bell rang. Silence.</p>",
      { highlight: "the bell rang", before: "The bell rang. Nobody moved.Later, ", after: ". Everyone left.Then" }, "the bell rang"
    ],
    "the nearest of repeated sentences with the same words around them" => [
      "<p>Ring, ring.</p>#{"<p>A line of the song.</p>" * 60}<p id='it'>Ring, ring.</p>", { highlight: "Ring, ring.", progression: 0.95 }, "Ring, ring."
    ],
    "text across paragraphs, with a space that the file does not have" => [
      "<p id='it'>He closed the door.</p><p>She opened the window.</p>",
      { highlight: "closed the door. She opened", before: "He ", after: " the window." }, "closed the door.She opened"
    ],
    "text whose lines are broken and indented in the file" => [
      "<p id='it'>A long\n      sentence, broken\n      over lines.</p>",
      { highlight: "long sentence, broken over", before: "A ", after: " lines." }, "long\n      sentence, broken\n      over"
    ],
    "text with soft hyphens that the selection does not have" => [
      "<p id='it'>An extra\u00ADordi\u00ADnary under\u00ADtaking.</p>", { highlight: "extraordinary undertaking" }, "extra\u00ADordi\u00ADnary under\u00ADtaking"
    ],
    "text without the soft hyphens that the selection has" => [
      "<p id='it'>An extraordinary undertaking.</p>", { highlight: "extra\u00ADordinary under\u00ADtaking" }, "extraordinary undertaking"
    ],
    "text with narrow spaces and word joiners" => [
      "<p id='it'>Wait\u2060\u200A—\u200Awhat\u00A0now\u202F?</p>", { highlight: "Wait — what now ?" }, "Wait\u2060\u200A—\u200Awhat\u00A0now\u202F?"
    ],
    "text that the book shows in capitals" => [
      "<p id='it' style='text-transform: uppercase'>Die große Straße</p>", { highlight: "GROSSE STRASSE" }, "große Straße"
    ],
    "a word, not the start of an accented one" => [
      "<p>Her resum\u00E9, her resume\u0301.</p><p id='it'>They resume.</p>", { highlight: "resume", progression: 0 }, "resume"
    ],
    "a word, not the end of an accented one" => [ "<p>\u01C6ivot</p><p id='it'>\u017Eivot</p>", { highlight: "\u017Eivot", progression: 0 }, "\u017Eivot" ],
    "a Korean syllable, not the start of another" => [ "<p>각각</p><p id='it'>가</p>", { highlight: "가", progression: 0 }, "가" ],
    "Arabic" => [ "<p id='it' dir='rtl'>كان يا ما\n      كان في قديم الزمان</p>", { highlight: "يا ما كان في", before: "كان " }, "يا ما\n      كان في" ],
    "Chinese" => [ "<p id='it'>詩曰：\n      混沌未分天地亂</p>", { highlight: "詩曰： 混沌未分" }, "詩曰：\n      混沌未分" ],
    "Hindi" => [ "<p id='it'>आदि पर्व\n      अध्याय एक</p>", { highlight: "पर्व अध्याय" }, "पर्व\n      अध्याय" ],
    "Greek" => [ "<p id='it'>Μῆνιν ἄειδε\n      θεὰ Πηληϊάδεω</p>", { highlight: "ἄειδε θεὰ" }, "ἄειδε\n      θεὰ" ]
  }.each do |name, (markup, quote, words)|
    context "with a highlight from a native reader" do
      let(:book) { epub_book(markup) }

      it "draws it on #{name}" do
        annotation = native_highlight(**quote)
        open_reader
        expect_drawn(annotation, words, element: "it")
      end
    end
  end

  context "with highlights that cannot be located" do
    let(:book) { epub_book("<p id='it'>He closed the door.</p>") }

    it "keeps them in the list with their text and still draws the others" do # rubocop:disable RSpec/ExampleLength
      lost = native_highlight(highlight: "words of another edition")
      malformed = native_highlight(highlight: "a client's mistake").tap { |it| it.update!(locator: it.locator.merge("text" => { "highlight" => 12 })) }
      found = native_highlight(highlight: "closed the door")
      open_reader
      expect_drawn(found, "closed the door", element: "it")

      open_tool "Notes and highlights"
      [ lost, malformed ].each do |annotation|
        expect(page).to have_css("[data-annotation-id='#{annotation.id}']", text: annotation.text)
        expect(page).to have_css("[data-annotation-id='#{annotation.id}'] [data-annotation-missing]")
      end
      expect(page).to have_no_css("[data-annotation-id='#{found.id}'] [data-annotation-missing]")
      expect(user.annotations.count).to eq(3)
    end
  end

  context "with a word that a section holds alone, and an unknown href" do
    let(:book) { book_of("title" => "<h1>Emma</h1>", "one" => "<p id='it'>Then Emma walked home.</p>") }

    it "draws it where the words around it match, not on the title page" do
      annotation = native_highlight(highlight: "Emma", href: "part0003.html", before: "Then ", after: " walked home.")
      open_reader
      open_tool "Notes and highlights"
      find("[data-annotation-id='#{annotation.id}'] a").click
      expect_drawn(annotation, "Emma", element: "it")
    end

    it "keeps it as not found when only the title page has the word" do
      annotation = native_highlight(highlight: "Emma", href: "part0003.html", before: "Miss ", after: " Woodhouse, handsome, clever, and rich")
      open_reader
      open_tool "Notes and highlights"
      expect(page).to have_css("[data-annotation-id='#{annotation.id}'] [data-annotation-missing]")
    end
  end

  context "when a highlight is opened from the book page" do
    let(:book) { epub_book(text: "The old harbour was quiet.") }

    it "opens the book at its words, without a CFI" do
      annotation = native_highlight(highlight: "old harbour", href: "OEBPS/chapter3.xhtml", progression: 0.9)
      visit book_path(book)
      click_link "old harbour"
      expect(page).to have_css("[data-reader-target='chapter']", text: "Chapter 3")
      expect_drawn(annotation, "old harbour")
    end

    it "opens the book at its words when its href is unknown, as in a converted file" do
      native_highlight(highlight: "chapter 3, paragraph 2", href: "part0003.html",
        before: "The quick brown fox jumps over the lazy dog. Emma, ", after: ". The quick brown fox jumps over the lazy dog.")
      visit book_path(book)
      click_link "chapter 3, paragraph 2"
      expect(page).to have_css("[data-reader-target='chapter']", text: "Chapter 3")
    end
  end

  context "with a note another reader shared from a native client" do
    let(:book) { epub_book("<p>Ring, ring.</p>#{"<p>A line of the song.</p>" * 200}<p id='it'>He closed the door.</p>") }

    before do
      SearchIndexJob.perform_now(book.id)
      ReadStatus.set(user:, book:, status: :read)
      # A progression counted on other pages: the words tell the place.
      native_highlight(highlight: "closed the door", before: "He ", after: ".", progression: 0.1)
        .update!(user: create(:user, name: "Camille"), note: "Look at this", shared: true)
    end

    def expect_words_on_screen
      page.document.synchronize(5) do
        on_screen = page.evaluate_script(<<~JS)
          (() => {
            const { doc } = document.querySelector("foliate-view").renderer.getContents()[0]
            const frame = doc.defaultView.frameElement.getBoundingClientRect()
            const left = frame.left + (doc.getElementById("it")?.getBoundingClientRect().left ?? NaN)
            return left >= 0 && left < innerWidth
          })()
        JS
        raise Capybara::ExpectationNotMet, "the words of the note are not on screen" unless on_screen
      end
    end

    it "opens it at its words, in the reader and from the book page" do
      open_reader
      click_button "Camille left a note"
      within("#together_panel[open]") { click_link "Open in the book" }
      expect(page).to have_css(".sr-return", text: "Back to")
      expect_words_on_screen

      visit book_path(book)
      click_link "Open in the book"
      expect(page).to have_no_css("[data-reader-target='loading']:not([hidden])")
      expect_words_on_screen
    end
  end

  context "with a highlight made on the web, in a file replaced since by an edition with one more section" do
    let(:chapters) { { "one" => "<p id='it'>The first chapter.</p>", "two" => "<p id='it'>The second chapter.</p>" } }
    let(:book) { book_of(chapters) }

    it "opens the book at its words, not where its CFI leads now" do # rubocop:disable RSpec/ExampleLength
      settle(book.absolute_path) # The browser asks for the file again when it is newer, to the second.
      open_reader
      page.execute_script("document.querySelector('foliate-view').goTo('OEBPS/two.xhtml')")
      page.document.synchronize(5) { raise Capybara::ExpectationNotMet unless page.evaluate_script("document.querySelector('foliate-view').renderer.getContents()[0]?.index") == 1 }
      highlight_element("it")
      annotation = user.annotations.sole
      expect(annotation.locator).to include("href" => "OEBPS/two.xhtml", "locations" => include("cfi" => start_with("epubcfi(/6/4!")))

      write_book({ "preface" => "<p id='it'>A word to the reader.</p>" }.merge(chapters))
      visit book_path(book)
      click_link "The second chapter."
      expect(page).to have_no_css("[data-reader-target='loading']:not([hidden])")
      expect_drawn(annotation, "The second chapter.", element: "it")
    end
  end

  context "with a highlight made on the web" do
    # The emoji sits where the context is cut: half of it would not be valid JSON.
    let(:book) { epub_book("<p>😀#{"b" * 199}</p><p id='it'>He closed the door.\n    Twice.</p><p>#{"a" * 198}😀</p>") }

    it "carries the book's own text, its context and its place, and is found again without its CFI" do # rubocop:disable RSpec/ExampleLength
      open_reader
      highlight_element("it")
      annotation = user.annotations.sole
      expect_drawn(annotation, "He closed the door.\n    Twice.", element: "it")
      expect(annotation.locator).to include("href" => "OEBPS/chapter1.xhtml", "type" => "application/xhtml+xml")
      expect(annotation.locator["text"]).to match("before" => "\uFFFD#{"b" * 199}", "highlight" => "He closed the door.\n    Twice.", "after" => start_with("a" * 198))
      expect(annotation.locator.dig("locations", "progression")).to be_between(0.5, 0.95)

      annotation.update!(locator: annotation.locator.merge("locations" => annotation.locator["locations"].except("cfi")))
      open_reader
      expect_drawn(annotation, "He closed the door.\n    Twice.", element: "it")
    end
  end

  context "with a selection longer than the quote, cut in the middle of an emoji" do
    let(:book) { epub_book("<p id='it'>#{"a" * 4_999}😀#{"b" * 50}</p>") }

    it "keeps whole characters, and is found again" do
      open_reader
      highlight_element("it")
      annotation = user.annotations.sole
      expect(annotation.locator["text"]).to include("highlight" => "a" * 4_999, "after" => start_with("😀b"))
      open_reader
      expect_drawn(annotation, "#{"a" * 4_999}😀#{"b" * 50}", element: "it")
    end
  end

  %w[ mobi azw3 ].each do |format|
    context "with a Kindle book (#{format}), that native readers open as a converted EPUB" do
      let(:book) do
        FileUtils.cp(file_fixture("conversion/alice.#{format}"), library.path)
        create(:book, library: library, relative_path: "alice.#{format}", format: format, status: "ready", title: "Alice")
      end

      # The text of each page of the converted file, by href.
      def converted_pages
        target = Pathname(library.path).join("converted.epub")
        Epub::MobiConverter.call(book, target)
        Zip::File.open(target) do |zip|
          zip.glob("**/*.{html,xhtml}").to_h { |page| [ page.name, Nokogiri::XML(page.get_input_stream.read).at_css("body").text ] }
        end
      end

      it "finds a highlight of the converted file by its words, although its href is unknown" do
        words = "“Curiouser and curiouser!” cried Alice"
        href, text = converted_pages.find { |_, page_text| page_text.include?(words) }
        before, after = text.split(words)
        annotation = native_highlight(highlight: words, href: href, before: before.last(200), after: after.first(200))

        open_reader
        open_tool "Notes and highlights"
        find("[data-annotation-id='#{annotation.id}'] a").click
        expect_drawn(annotation, words)
      end
    end
  end
end
