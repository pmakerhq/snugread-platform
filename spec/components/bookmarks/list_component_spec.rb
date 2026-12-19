require "rails_helper"
require "view_component/test_helpers"
require "capybara/rspec"

RSpec.describe Bookmarks::ListComponent, type: :component do
  include ViewComponent::TestHelpers
  include Capybara::RSpecMatchers

  let(:book) { create(:book) }
  let(:user) { create(:user) }

  it "shows the empty state" do
    render_inline(described_class.new(book: book, bookmarks: []))

    expect(page).to have_css("turbo-frame#bookmarks", text: "No bookmarks yet. Press B or the bookmark button to add one.")
    expect(page).to have_no_css("ul")
  end

  it "lists the bookmarks in the given order, each linking into the reader with actions named after it" do
    first = create(:bookmark, user: user, book: book, label: "Opening", locator: { "href" => "a", "locations" => { "totalProgression" => 0.1 } })
    second = create(:bookmark, user: user, book: book, label: "Ending " + ("x" * 150), locator: { "href" => "a", "locations" => { "totalProgression" => 0.9 } })
    render_inline(described_class.new(book: book, bookmarks: [ first, second ]))

    expect(page).to have_css("ul[aria-label='Bookmarks'] > li", count: 2)
    paths = Rails.application.routes.url_helpers
    expect(page.all("li a[href*=reader]").map { |link| link[:href] }).to eq([ paths.book_reader_path(book, bookmark: first.id), paths.book_reader_path(book, bookmark: second.id) ])
    expect(page).to have_css("li:first-child", text: "10%")
    expect(page).to have_css("button[aria-label='Delete bookmark Opening']")
    expect(page).to have_css("a[aria-label='Rename bookmark Opening']")
    expect(page).to have_css("li[data-locator]", count: 2)
    expect(page).to have_css("span.truncate[title='#{second.label}']")
  end

  it "escapes labels" do
    bookmark = create(:bookmark, user: user, book: book, label: "<script>alert(1)</script>")
    render_inline(described_class.new(book: book, bookmarks: [ bookmark ]))

    expect(page).to have_no_css("script")
    expect(page).to have_text("<script>alert(1)</script>")
  end
end
