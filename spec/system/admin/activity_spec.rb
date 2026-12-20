require "rails_helper"

RSpec.describe "Background activity", :library_roots, type: :system do
  let(:book) { create(:book, title: "Astérix tome 36") }

  before do
    admin = create(:user, :admin)
    visit new_session_path
    fill_in "Email address", with: admin.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    page.has_button?("account_menu_button") # wait for the redirect
  end

  it "leads from the attention badge to the failed jobs, retried and discarded in place" do # rubocop:disable RSpec/ExampleLength
    solid_queue_job(MetadataEnrichmentJob.new(book.id), :running)
    solid_queue_job(SearchIndexJob.new(book.id), :failed, error: ActiveRecord::StatementTimeout.new("SQLite3::BusyException: database is locked"))
    solid_queue_job(DuplicateDetectionJob.new(book.id), :failed, error: Errno::ENOENT.new("a.epub"))
    visit root_path

    expect(page).to have_css("#account_menu_button", text: "2 items need your attention")
    click_button "account_menu_button"
    click_link "Background activity"

    expect(page).to have_content("Looking up metadata")
    expect(page).to have_content("The database was busy for too long")
    click_button "Retry Indexing for search · Astérix tome 36"
    expect(page).to have_content("Job queued again")
    expect(page).to have_no_content("The database was busy for too long")

    accept_confirm { click_button "Discard Looking for duplicates · Astérix tome 36" }
    expect(page).to have_content("Job discarded")
    expect(page).to have_content("No failed jobs.")
  end
end
