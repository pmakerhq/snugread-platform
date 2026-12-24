require "rails_helper"

RSpec.describe "Status filter", :library_roots, type: :request do # rubocop:disable RSpec/MultipleMemoizedHelpers
  let(:user) { create(:user) }
  let(:library) { create(:library, name: "Novels") }
  let(:series) { Series.create!(name: "Saga") }
  let!(:reading) { create(:book, library:, title: "Alpha", sort_title: "alpha", status: "ready", series:, series_position: 1) }
  let!(:plain) { create(:book, library:, title: "Beta", sort_title: "beta", status: "ready", series:, series_position: 2) }

  before do
    create(:read_status, user:, book: reading, status: :reading)
    author = Author.for_name("Jane Writer")
    [ reading, plain ].each { |book| book.book_authors.create!(author:, position: 0) }
    sign_in_as(user)
  end

  it "filters the library, keeping the filter in pagination links" do
    listed = -> { Nokogiri::HTML(response.body).at_css("#library_books").text }
    get library_path(library.slug, status: "reading")
    expect(listed.call).to include("Alpha")
    expect(listed.call).not_to include("Beta")

    get library_path(library.slug, status: "none")
    expect(listed.call).to include("Beta")
    expect(listed.call).not_to include("Alpha")
  end

  it "filters series and author pages" do
    get series_path(series, status: "none")
    expect(response.body).to include("Beta")
    expect(response.body).not_to include(">Alpha<")

    get author_path(Author.first, status: "reading")
    expect(response.body).to include("Alpha")
    expect(response.body).not_to include(">Beta<")
  end

  it "shows a message when nothing matches and ignores an unknown value" do
    get library_path(library.slug, status: "read")
    expect(response.body).to include("No books match this status.")

    get library_path(library.slug, status: "bogus")
    expect(response.body).to include("Alpha").and include("Beta")
  end
end
