require "rails_helper"

RSpec.describe "Reader display settings", :library_roots, type: :system do
  let(:library) { create(:library, name: "Novels") }
  let(:root) { Pathname(library.path) }
  let(:user) { create(:user) }

  def sign_in(user)
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    page.has_content?("Novels")
  end

  def open_reader
    sample_books.epub(root.join("emma.epub"), title: "Emma", author: "Jane Austen", chapters: 3)
    book = create(:book, library: library, relative_path: "emma.epub", format: "epub", status: "ready", title: "Emma")
    visit book_path(book)
    click_link "Read"
    expect(page).to have_css("[data-reader-target='stage'] foliate-view")
    expect(page).to have_no_css("[data-reader-target='loading']:not([hidden])")
  end

  it "applies dark theme and a larger size at once, keeps them after a reload and on another session" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
    sign_in(user)
    open_reader
    expect(page).to have_no_css("html[data-theme]")

    click_button "Display settings"
    within "dialog.sr-sheet" do
      choose "Dark", allow_label_click: true
      click_button "Larger text"
      expect(page).to have_css("output", text: "120%")
    end
    expect(page).to have_css("html[data-theme='dark']")

    # Saved after the 500 ms debounce.
    Timeout.timeout(5) { sleep 0.1 until user.reload.reader_settings.values_at("theme", "font_size") == [ "dark", 120 ] }
    expect(page).to have_no_css("[role=status]:not([hidden])", text: "Settings not saved")

    page.refresh
    expect(page).to have_css("html[data-theme='dark']")
    expect(page).to have_css("[data-reader-target='stage'] foliate-view")
    click_button "Display settings"
    expect(page).to have_checked_field("Dark", visible: :all)
    expect(page).to have_css("output", text: "120%")

    using_session("other device") do
      sign_in(user)
      visit book_reader_path(Book.last)
      expect(page).to have_css("html[data-theme='dark']")
    end
  end

  it "offers the OpenDyslexic font and sepia theme" do # rubocop:disable RSpec/MultipleExpectations
    sign_in(user)
    open_reader

    click_button "Display settings"
    within "dialog.sr-sheet" do
      choose "Dyslexia friendly", allow_label_click: true
      choose "Sepia", allow_label_click: true
    end
    expect(page).to have_css("html[data-theme='sepia']")
    Timeout.timeout(5) { sleep 0.1 until user.reload.reader_settings.values_at("theme", "font") == [ "sepia", "dyslexic" ] }
  end

  it "lays the four font options out as an even two by two grid" do
    sign_in(user)
    open_reader

    click_button "Display settings"
    boxes = page.evaluate_script(<<~JS)
      [...document.querySelectorAll("dialog.sr-sheet .sr-segmented--grid .sr-segmented__item")]
        .map(item => { const box = item.getBoundingClientRect(); return [ Math.round(box.top), Math.round(box.width) ] })
    JS
    expect(boxes.size).to eq(4)
    expect(boxes.map(&:first).tally.values).to eq([ 2, 2 ])
    expect(boxes.map(&:last).uniq.size).to eq(1)
  end
end
