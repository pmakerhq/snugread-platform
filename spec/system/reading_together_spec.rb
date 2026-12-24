require "rails_helper"

RSpec.describe "Reading together", :library_roots, type: :system do
  include ActiveJob::TestHelper

  let(:book) { novel(create(:library, name: "Novels")) }
  let!(:camille) { create(:user, name: "Camille") }
  let!(:ana) { create(:user, name: "Ana") }

  before do
    # The test cable adapter delivers to no browser: use the in-process one.
    ActionCable.server.config.cable = { "adapter" => "async" }
    ActionCable.server.restart
  end

  after do
    ActionCable.server.config.cable = { "adapter" => "test" }
    ActionCable.server.restart
  end

  def sign_in(user)
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    expect(page).to have_button("account_menu_button")
  end

  # Turbo sends a refresh half a second after the change.
  def deliver
    perform_enqueued_jobs
    sleep 0.7
    perform_enqueued_jobs
  end

  def open_reader
    visit book_reader_path(book)
    expect(page).to have_css("[data-reader-target='stage'] foliate-view")
    expect(page).to have_no_css("[data-reader-target='loading']:not([hidden])", wait: 20)
  end

  it "gives a note to who has read past it, in the reader, and takes it back" do # rubocop:disable RSpec/ExampleLength
    note_on(camille, book, "one", "Alpha", note: "Look at this", shared: false)
    read_to(ana, book, "three", share: 0.2)

    using_session(:ana) do
      sign_in(ana)
      open_reader
      expect(page).to have_no_css(".sr-together-cue")
    end

    sign_in(camille)
    open_reader
    open_tool "Notes and highlights"
    click_button "Share with other readers"
    expect(page).to have_button("Stop sharing")
    deliver

    using_session(:ana) do
      click_button "Camille left a note"
      within("#together_panel[open]") { expect(page).to have_content("Look at this").and have_content("Alpha") }
    end

    click_button "Stop sharing"
    expect(page).to have_button("Share with other readers")
    deliver

    using_session(:ana) { expect(page).to have_no_content("Look at this").and have_css("#together_panel[open]") }
  end

  it "opens a note of a native client, which has no CFI, in its chapter, and leaves the position as it was" do # rubocop:disable RSpec/ExampleLength
    note = note_on(camille, book, "two", "Epsilon")
    # Its share of the book was counted on other pages: the chapter is what it is sure of.
    note.update!(locator: note.locator.merge("locations" => { "progression" => 0.5, "totalProgression" => 0.01 }))
    read_to(ana, book, "three", share: 0.2)
    saved = ana.reading_progresses.sole.locator

    sign_in(ana)
    open_reader
    click_button "Camille left a note"
    within("#together_panel[open]") { click_link "Open" }
    expect(page).to have_css(".sr-return", text: "Back to")
    expect(page.evaluate_script("document.querySelector('foliate-view').renderer.getContents()[0].index")).to eq(1)
    visit book_path(book)
    expect(ana.reading_progresses.sole.locator).to eq(saved)
  end

  it "invites, then says who got there and nothing more" do # rubocop:disable RSpec/ExampleLength
    ana.update!(name: nil)
    using_session(:ana) do
      sign_in(ana)
      visit root_path
      expect(page).to have_no_content("Reading together")
    end

    sign_in(camille)
    visit book_path(book)
    click_link "Choose a stopping point"
    select "Chapter two · #{(section(book, "two").end_fraction * 100).round}%", from: "Read up to the end of"
    click_button "Suggest it"
    expect(page).to have_content("The other readers can see this stopping point and join.")
    deliver

    using_session(:ana) do
      expect(page).to have_content("Camille suggests reading together:").and have_no_content("Chapter two")
      fill_in "Your name", with: "Ana"
      click_button "Join"
      expect(page).to have_content("You are at 0%.")
    end
    deliver
    expect(page).to have_content(/Ana\s+On the way/)

    read_to(ana.reload, book, "two")
    deliver
    expect(page).to have_content(/Ana\s+There/)
    using_session(:ana) { expect(page).to have_content("Up to the end of Chapter two").and have_content("You are there.") }
  end
end
