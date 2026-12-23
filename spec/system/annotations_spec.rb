require "rails_helper"

RSpec.describe "Highlights and annotations", :library_roots, type: :system do
  let(:library) { create(:library, name: "Novels") }
  let(:root) { Pathname(library.path) }
  let!(:book) do
    sample_books.epub(root.join("emma.epub"), title: "Emma", author: "Jane Austen")
    create(:book, library: library, relative_path: "emma.epub", format: "epub", status: "ready", title: "Emma", sort_title: "emma")
  end
  let!(:user) { create(:user) }

  def sign_in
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
  end

  # Selects the first words of the current section, as a mouse selection would.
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

  def selected_text = page.evaluate_script("document.querySelector('foliate-view').renderer.getContents()[0].doc.getSelection().toString()")

  def drawn_highlights
    page.evaluate_script("document.querySelector('foliate-view').renderer.getContents()[0].overlayer.element.querySelectorAll('rect').length")
  end

  before { sign_in }

  it "highlights a selection in green with a note, redraws it after a reload, changes its color, lists it on the book page, and deletes it" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
    open_reader
    select_text
    excerpt = selected_text
    expect(excerpt.length).to be >= 5

    within ".sr-hl-popover" do
      click_button "Green highlight"
      click_button "Add note"
      fill_in "Note", with: "A fine passage"
      click_button "Save note"
    end
    expect(page).to have_css(".sr-hl-popover button[aria-pressed='true']", text: "Green highlight")
    expect(page).to have_css(".sr-hl-popover button", text: "Edit note")
    expect(drawn_highlights).to be > 0
    annotation = user.annotations.sole
    expect(annotation).to have_attributes(color: "green", note: "A fine passage", text: excerpt)
    expect(annotation.locator.dig("locations", "cfi")).to start_with("epubcfi(")

    open_reader
    expect(page).to have_css(".sr-hl-popover[popover]", visible: :all)
    expect { drawn_highlights }.not_to raise_error
    sleep 0.5
    expect(drawn_highlights).to be > 0

    open_tool "Notes and highlights"
    within "dialog.sr-drawer" do
      expect(page).to have_css("li.sr-hl--green", text: "A fine passage")
      expect(page).to have_css("[data-annotation-missing][hidden]", visible: :all)
      expect(page).to have_link("Export (Markdown)", href: book_annotations_path(book, format: :md))
    end
    click_button "Close notes and highlights"

    visit book_path(book)
    expect(page).to have_css("h2", text: "Highlights")
    expect(page).to have_css("li.sr-hl--green blockquote", text: excerpt.strip.first(10))
    expect(page).to have_link("Export (Markdown)")

    open_reader
    sleep 0.5
    select_text(20)
    find(".sr-hl-popover button", text: "Pink highlight", visible: :all).click
    expect(page).to have_css(".sr-hl-popover button[aria-pressed='true']", text: "Pink highlight", visible: :all)
    expect(user.annotations.count).to eq(2)

    find(".sr-hl-popover button", text: "Blue highlight", visible: :all).click
    expect(page).to have_css(".sr-hl-popover button[aria-pressed='true']", text: "Blue highlight", visible: :all)
    expect(user.annotations.order(:id).last.color).to eq("blue")

    open_tool "Notes and highlights"
    within "dialog.sr-drawer" do
      expect(page).to have_css("li.sr-hl--blue")
      first("li.sr-hl--blue button[aria-label='Delete highlight']").click
      expect(page).to have_no_css("li.sr-hl--blue")
    end
    expect(user.annotations.count).to eq(1)
  end

  it "highlights the selection in yellow with the h shortcut and ignores a one-character selection" do # rubocop:disable RSpec/ExampleLength
    open_reader
    select_text(1)
    page.execute_script("document.querySelector('foliate-view').renderer.getContents()[0].doc.dispatchEvent(new KeyboardEvent('keydown', { key: 'h', bubbles: true }))")
    sleep 0.6
    expect(user.annotations.count).to eq(0)

    select_text(15)
    page.execute_script("document.querySelector('foliate-view').renderer.getContents()[0].doc.dispatchEvent(new KeyboardEvent('keydown', { key: 'h', bubbles: true }))")
    expect(page).to have_css(".sr-hl-popover button[aria-pressed='true']", text: "Yellow highlight")
    expect(user.annotations.sole.color).to eq("yellow")
  end

  describe "highlights without a CFI, from a native client" do
    # "Harbour" is in the first and the last chapters.
    let!(:book) do
      sample_books.epub(root.join("emma.epub"), title: "Emma", author: "Jane Austen", extra_body: "<p>Harbour lights.</p>", text: "The old Harbour was quiet.")
      create(:book, library: library, relative_path: "emma.epub", format: "epub", status: "ready", title: "Emma", sort_title: "emma")
    end

    def highlight(href, **context)
      create(:annotation, user: user, book: book, text: "Harbour",
        locator: { "href" => href, "locations" => { "progression" => 0.5 }, "text" => { "highlight" => "Harbour", **context.stringify_keys } })
    end

    # Opens the highlight from the panel.
    def open_highlight(annotation)
      open_reader
      open_tool "Notes and highlights"
      within("dialog.sr-drawer li[data-annotation-id='#{annotation.id}']") { find("[data-action~='reader-annotations#jump']").click }
    end

    {
      "the chapter of its href, even when the words around it differ" => [ "OEBPS/chapter3.xhtml", { before: "different ", after: " words" } ],
      "the chapter of an href with a leading slash, without context" => [ "/OEBPS/chapter3.xhtml", { before: nil, after: nil } ],
      "another chapter with the same words around it when its href is unknown" => [ "OEBPS/gone.xhtml", { before: "The old ", after: " was quiet" } ]
    }.each do |place, (href, context)|
      it "opens the highlight in #{place}" do
        open_highlight(highlight(href, **context))
        expect(page).to have_css("[data-reader-target='chapter']", text: "Chapter 3")
        expect(drawn_highlights).to be > 0
      end
    end

    it "reports a highlight found nowhere instead of drawing it in the wrong chapter" do
      annotation = highlight("OEBPS/gone.xhtml", before: "different ", after: " words")
      open_reader
      open_tool "Notes and highlights"
      expect(page).to have_css("[data-annotation-id='#{annotation.id}'] [data-annotation-missing]")
    end
  end

  it "never shows another user's highlights" do
    create(:annotation, book: book, text: "secret passage")
    open_reader
    open_tool "Notes and highlights"
    expect(page).to have_text("No highlights yet. Select text to highlight it.")
  end
end
