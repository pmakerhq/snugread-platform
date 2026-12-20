require "rails_helper"

RSpec.describe "Live updates", :library_roots, type: :system do
  include ActiveJob::TestHelper

  let(:library) { create(:library, name: "Novels") }
  let(:dir) { Pathname(Dir.mktmpdir("snugread-live")) }
  let!(:user) { create(:user, :admin) }

  def sign_in
    visit new_session_path
    fill_in "Email address", with: user.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    page.has_button?("account_menu_button")
  end

  before do
    # The test cable adapter delivers to no browser: use the in-process one.
    ActionCable.server.config.cable = { "adapter" => "async" }
    ActionCable.server.restart
    3.times { |n| sample_books.epub(dir.join("book-#{n}.epub"), title: "Live #{n}", author: "Jane Doe") }
    create(:book, library:, title: "Already here", sort_title: "Already here", status: :ready, relative_path: "here.epub")
  end

  after do
    FileUtils.rm_rf(dir)
    ActionCable.server.config.cable = { "adapter" => "test" }
    ActionCable.server.restart
  end

  it "shows uploaded books in another session without reload, then their analysis" do # rubocop:disable RSpec/ExampleLength
    using_session(:watcher) do
      sign_in
      visit library_path(library.slug)
      expect(page).to have_css(".sr-book", count: 1)
      @watcher = page
    end

    sign_in
    visit new_library_upload_path(library)
    attach_file "files[]", 3.times.map { |n| dir.join("book-#{n}.epub").to_s }, make_visible: true
    expect(page).to have_css(".sr-upload--done", count: 3)

    using_session(:watcher) do
      perform_enqueued_jobs(only: LiveUpdatesJob)
      expect(page).to have_css(".sr-book", count: 4)
      expect(page).to have_css(".sr-pill", text: "Queued", count: 3)
      expect(page).to have_button("Analyzing 0 of 3 books")

      perform_enqueued_jobs(only: BookAnalysisJob)
      perform_enqueued_jobs(only: LiveUpdatesJob)
      expect(page).to have_no_css(".sr-pill", text: "Queued")
      expect(page).to have_css(".sr-book__title", text: "Live 1")
      expect(page).to have_no_css("#activity_indicator button")
    end
  end

  it "keeps the checked books when a live refresh morphs the page" do # rubocop:disable RSpec/ExampleLength
    create(:book, library:, title: "Second", sort_title: "Second", status: :ready, relative_path: "second.epub")
    sign_in
    visit library_path(library.slug)
    check "Select Already here"
    check "Select Second"
    expect(page).to have_css("[role=status]", text: "2 books selected")

    create(:book, library:, title: "Third", sort_title: "Third", status: :ready, relative_path: "third.epub")
    Turbo::StreamsChannel.broadcast_refresh_to(Books::LiveUpdates::STREAM)

    expect(page).to have_css(".sr-book", count: 3)
    expect(page).to have_checked_field("Select Already here")
    expect(page).to have_checked_field("Select Second")
    expect(page).to have_no_checked_field("Select Third")
    expect(page).to have_css("[role=status]", text: "2 books selected")
  end
end
