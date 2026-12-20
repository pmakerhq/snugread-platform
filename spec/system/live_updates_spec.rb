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
    page.has_content?("Signed in as")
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
end
