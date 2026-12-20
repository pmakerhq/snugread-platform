require "rails_helper"

RSpec.describe "My books", :library_roots, type: :request do # rubocop:disable RSpec/MultipleMemoizedHelpers
  let(:user) { create(:user) }
  let(:library) { create(:library, name: "Novels") }
  let!(:early) { create(:book, library:, title: "Early", sort_title: "early", status: "ready") }
  let!(:late) { create(:book, library:, title: "Late", sort_title: "late", status: "ready") }
  let!(:other) { create(:book, library:, title: "Others", sort_title: "others", status: "ready") }
  let!(:gone) { create(:book, library:, title: "Gone", sort_title: "gone", status: "ready", removed_at: Time.current) }

  before do
    create(:read_status, user:, book: early, status: :reading, updated_at: 2.days.ago)
    create(:read_status, user:, book: late, status: :reading, updated_at: 1.day.ago)
    create(:read_status, user:, book: gone, status: :reading)
    create(:read_status, user: create(:user), book: other, status: :reading)
    sign_in_as(user)
  end

  it "lists the tab's books by last change, hiding removed books and other users' statuses" do
    get my_books_path(status: "reading")

    expect(response.body.scan(/Early|Late|Others|Gone/).uniq).to eq(%w[ Late Early ])
    expect(response.body).to include('aria-current="page"')
    expect(response.body).not_to include("Heroicon: Failed") # every header icon exists in the bundled set
  end

  it "shows each book's own reading progress and links only the compiled stylesheet" do
    create(:reading_progress, user:, book: late, percentage: 0.42)
    create(:reading_progress, user: create(:user), book: early, percentage: 0.9)

    get my_books_path(status: "reading")

    expect(response.body).to include("Reading, 42%", "width:42%")
    expect(response.body).not_to include("90%")
    expect(response.body).not_to include("application.tailwind")
  end

  it "defaults to Reading and shows an empty state per tab" do
    get my_books_path
    expect(response.body).to include("Late")

    get my_books_path(status: "read")
    expect(response.body).to include("Nothing read yet")
  end

  it "falls back to Reading for an unknown tab" do
    get my_books_path(status: "bogus")

    expect(response.body).to include("Late")
  end
end
