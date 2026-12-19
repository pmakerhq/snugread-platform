require "rails_helper"
require "view_component/test_helpers"
require "capybara/rspec"

RSpec.describe ReadingLists::UpNextComponent, type: :component do
  include ViewComponent::TestHelpers
  include Capybara::RSpecMatchers

  let(:user) { create(:user) }
  let(:first) { create(:book, title: "Part one", status: "ready") }
  let(:second) { create(:book, title: "Part two", status: "ready") }

  def build_list(name, books)
    create(:reading_list, user: user, name: name).tap { |list| books.each { |book| list.add(book) } }
  end

  it "renders nothing when the book is in no list" do
    expect(render_inline(described_class.new(user: user, book: first)).to_html).to be_blank
  end

  it "renders nothing when the book is the last of its list" do
    build_list("Saga", [ first, second ])
    expect(render_inline(described_class.new(user: user, book: second)).to_html).to be_blank
  end

  it "offers the next book of one list" do
    build_list("Saga", [ first, second ])
    render_inline(described_class.new(user: user, book: first))
    expect(page).to have_text("Up next in Saga: Part two")
    expect(page).to have_link("Part two", href: "/books/#{second.id}")
  end

  it "offers one line per list and ignores other users' lists" do
    third = create(:book, title: "Part three", status: "ready")
    build_list("Saga", [ first, second ])
    build_list("Club", [ first, third ])
    create(:reading_list, name: "Theirs").add(first)
    render_inline(described_class.new(user: user, book: first))
    expect(page).to have_css("li", count: 2)
    expect(page).to have_text("Up next in Club: Part three")
  end
end
