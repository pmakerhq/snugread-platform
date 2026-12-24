require "rails_helper"

RSpec.describe "Story so far and characters", :library_roots, type: :system do
  include ActiveJob::TestHelper

  let!(:user) { create(:user) }
  let(:book) { started_book(StartedBooks::LONG_NOVEL) }

  before do
    book
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    page.has_no_field?("Password")
  end

  def open_book
    visit book_reader_path(book)
    expect(page).to have_css("[data-reader-target='stage'] foliate-view")
    expect(page).to have_no_css("[data-reader-target='loading']:not([hidden])")
  end

  def select_in_page(words)
    page.execute_script(<<~JS, words)
      const { doc } = document.querySelector("foliate-view").renderer.getContents()[0]
      const walker = doc.createTreeWalker(doc.body, NodeFilter.SHOW_TEXT)
      let node
      while ((node = walker.nextNode()) && !node.data.includes(arguments[0])) {}
      const range = doc.createRange()
      range.setStart(node, node.data.indexOf(arguments[0]))
      range.setEnd(node, node.data.indexOf(arguments[0]) + arguments[0].length)
      doc.getSelection().removeAllRanges()
      doc.getSelection().addRange(range)
    JS
    expect(page).to have_css(".sr-hl-popover", visible: :visible)
  end

  it "reminds someone back after two weeks, once, without a dialog" do
    read_until(user, book, 2)
    user.reading_progresses.update_all(updated_at: 15.days.ago)
    open_book
    expect(page).to have_text("Need a reminder?")
    expect(page).to have_no_css("dialog[open]")

    within(".sr-toast") { click_button "Story so far" }
    within("#story_panel") do
      expect(page).to have_text("Where you stopped")
      expect(page).to have_no_text(StartedBooks::SPOILERS)
    end
    expect(page).to have_no_text("Need a reminder?")

    open_book
    expect(page).to have_no_text("Need a reminder?")
  end

  it "opens a selected name at its passages, and goes back to the list" do # rubocop:disable RSpec/ExampleLength
    read_until(user, book, 2)
    open_book
    # The page on screen is not read yet: it names people the panel does not know.
    select_in_page("weather. They walked by the river and talked")
    expect(page).to have_no_button("Character")
    page.execute_script("window.dispatchEvent(new CustomEvent('reader:selection', { detail: { text: 'Mr. Darcy' } }))")
    click_button "Character"

    within("#characters_panel") do
      expect(page).to have_css("mark", text: "Mr. Darcy")
      click_link "All characters"
      click_link "Mr. Bennet"
      expect(page).to have_css("h3:focus", text: "Mr. Bennet")
      click_link "All characters"
      fill_in "Find a name", with: "Wickham"
      click_button "Search"
      expect(page).to have_text("Not in what you have read")
    end
  end

  it "sums up what was read while the reader keeps the panel open" do
    use_reading_assistant
    read_until(user, book, 1)
    open_book
    open_tool "Story so far"
    click_button "Sum up what I have read"
    expect(page).to have_text("Summing up part 1 of 1. You can keep reading.")

    perform_enqueued_jobs(only: ReadingAssistantJob)
    expect(page).to have_text("Mr. Bennet and his lady talk.", wait: 10)
    expect(page).to have_css("#story_panel [role=status]", text: "The assistant has answered.", visible: :all)
  end
end
