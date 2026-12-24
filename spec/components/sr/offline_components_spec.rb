require "rails_helper"
require "view_component/test_helpers"
require "capybara/rspec"

RSpec.describe Sr::KeepOfflineComponent, type: :component do
  include ViewComponent::TestHelpers
  include Capybara::RSpecMatchers

  let(:book) { create(:book, title: "Emma", format: "epub", status: "ready") }

  it "renders every state hidden, for the browser to choose from" do
    render_inline(described_class.new(book:))

    expect(page).to have_css("[data-controller=keep-book][hidden]", visible: :all)
    expect(page).to have_css("[data-keep-book-target=keep][hidden] button", text: "Keep on this device", visible: :all)
    expect(page).to have_css("[data-keep-book-target=downloading][hidden] [role=progressbar][aria-label='Keeping on this device']", visible: :all)
    expect(page).to have_css("[data-keep-book-target=kept][hidden] button[aria-label='Remove from this device']", visible: :all)
  end

  it "gives menu items to a menu" do
    render_inline(described_class.new(book:, variant: :menu))
    expect(page).to have_css("[role=none][hidden] > button[role=menuitem][hidden]", count: 3, visible: :all)
  end

  it "renders nothing for a book the reader cannot open" do
    book.status = "failed"
    render_inline(described_class.new(book:))
    expect(page).to have_no_css("*", visible: :all)
  end

  it "puts the action of a toast under its text" do
    render_inline(Sr::ToastComponent.new(title: "Sign in", tone: :warning, timeout: nil)) { |toast| toast.with_action { "Go" } }
    expect(page).to have_css(".sr-toast--warning:not([data-notification-delay-value]) .sr-toast__action", text: "Go")
  end

  it "keeps the words of the reader pills for screen readers when they do not fit" do
    render_inline(Reader::SyncPillsComponent.new(compact: true))
    expect(page).to have_css("[data-reading-progress-target=offline][role=status][title='Offline, saved here'][hidden] .max-sm\\:sr-only", text: "Offline, saved here", visible: :all)
    expect(page).to have_css(".sr-pill--warning[data-reading-progress-target=error]", visible: :all)
  end
end
