require "rails_helper"

RSpec.describe "Highlights page and highlights that come back", :library_roots, type: :system do
  let(:library) { create(:library, name: "Novels") }
  let(:book) do
    sample_books.epub(Pathname(library.path).join("emma.epub"), title: "Emma", author: "Jane Austen", text: "The old Harbour was quiet.", chapters: 3)
    create(:book, library: library, relative_path: "emma.epub", format: "epub", status: "ready", title: "Emma", sort_title: "emma")
  end
  let(:user) { create(:user) }

  def highlight(text, **attributes) = create(:annotation, user: user, book: book, text: text, created_at: 1.month.ago, **attributes)

  before do
    create(:reading_progress, user: user, book: book, percentage: 0.5)
    highlight("The old Harbour was quiet", note: "Lovely évening",
              locator: { href: "OEBPS/chapter3.xhtml", title: "Chapter 3", locations: { totalProgression: 0.4, cfi: "epubcfi(/6/6!/4/4,/1:0,/1:25)" } })
    highlight("A second passage", color: "green")
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    page.has_css?("h2", text: "From your highlights")
  end

  it "answers each one in its place, with the keyboard, and brings back a dismissed one" do
    expect(page).to have_css(".sr-returning__item", count: 2)
    within(".sr-returning__item", text: "Harbour") { find_button("Not this one").send_keys(:enter) }
    expect(page).to have_text("This one won't come back.")
    expect(page.evaluate_script("document.activeElement.textContent.trim()")).to eq("Undo")
    find_button("Undo").send_keys(:enter)
    within(".sr-returning__item", text: "Harbour") { expect(page).to have_button("Not this one") }
    expect(page.evaluate_script("document.activeElement.textContent.trim()")).to eq("Show again later")

    within(".sr-returning__item", text: "second passage") { click_button "Show again later" }
    expect(page).to have_text("You'll see it again on #{(Date.current + 14).strftime("%B %-d")}.")
    expect(page.evaluate_script("document.activeElement.textContent")).to start_with("You'll see it")

    visit current_path
    expect(page).to have_css(".sr-returning__item", count: 1, text: "Harbour")
  end

  it "searches every highlight and clears the search" do
    click_link "All highlights"
    expect(page).to have_css("h1", text: "Highlights")
    expect(page).to have_css(".sr-passage", count: 2)

    fill_in "Search", with: "evening harb", id: "highlights_words"
    find_by_id("highlights_words").send_keys(:enter)
    expect(page).to have_css(".sr-passage", count: 1)
    expect(all(".sr-passage mark").map(&:text)).to eq(%w[ Harbour évening ])
    expect(page).to have_current_path(/words=evening\+harb/)

    fill_in "Search", with: "nowhere", id: "highlights_words"
    find_by_id("highlights_words").send_keys(:enter)
    click_link "Show all highlights"
    expect(page).to have_css(".sr-passage", count: 2)
    expect(page).to have_field("highlights_words", with: "")
  end

  it "opens the passage without losing the place in the book" do
    click_link "All highlights"
    within(".sr-passage", text: "Harbour") { click_link "Open in the book" }
    expect(page).to have_css("[data-reader-target='stage'] foliate-view")
    expect(page).to have_no_css("[data-reader-target='loading']:not([hidden])")
    expect(page).to have_css("[data-reader-target='chapter']", text: "Chapter 3")
    sleep 1
    visit highlights_path # leaving saves what is pending
    expect(page).to have_css(".sr-passage", count: 2)
    expect(user.reading_progresses.sole.percentage).to eq(0.5)
  end

  it "opens the passage of a native client, which has no CFI, at its words" do
    highlight("Harbour was", locator: { href: "OEBPS/chapter2.xhtml", locations: { progression: 0.5 }, text: { highlight: "Harbour was" } })
    click_link "All highlights"
    within(".sr-passage", text: /\AHarbour was/) { click_link "Open in the book" }
    expect(page).to have_css("[data-reader-target='chapter']", text: "Chapter 2")
  end
end
