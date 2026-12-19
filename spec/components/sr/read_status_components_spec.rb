require "rails_helper"
require "view_component/test_helpers"
require "capybara/rspec"

RSpec.describe "Read status components", :library_roots, type: :component do # rubocop:disable RSpec/DescribeClass
  include ViewComponent::TestHelpers
  include Capybara::RSpecMatchers

  let(:book) { create(:book, title: "Emma", status: "ready") }
  let(:user) { create(:user) }

  def status(name) = build(:read_status, user:, book:, status: name)

  describe Sr::ReadStatusBadgeComponent do
    it "renders only its wrapper without a status" do
      render_inline(described_class.new(book:, read_status: nil))

      expect(page).to have_css("#read_badge_book_#{book.id}")
      expect(page).to have_no_css(".sr-pill")
    end

    it "writes the status as text" do
      render_inline(described_class.new(book:, read_status: status(:to_read)))
      expect(page).to have_css(".sr-pill", text: "To read")

      render_inline(described_class.new(book:, read_status: status(:read)))
      expect(page).to have_css(".sr-pill--success", text: "Read")
    end

    it "is translated" do
      I18n.with_locale(:fr) { render_inline(described_class.new(book:, read_status: status(:reading))) }

      expect(page).to have_css(".sr-pill--reading", text: "En cours")
    end
  end

  describe Sr::ReadStatusControlComponent do
    it "marks the current status with aria-pressed and offers Clear" do
      render_inline(described_class.new(book:, read_status: status(:reading)))

      expect(page).to have_css("button[aria-pressed=true]", text: "Reading", count: 1)
      expect(page).to have_css("button[aria-pressed=false]", count: 2)
      expect(page).to have_button("Clear")
    end

    it "has no Clear without a status and is translated" do
      I18n.with_locale(:fr) { render_inline(described_class.new(book:, read_status: nil)) }

      expect(page).to have_button("À lire")
      expect(page).to have_no_button("Effacer")
    end
  end

  describe Sr::ReadStatusMenuComponent do
    it "lists the statuses as radio items" do
      render_inline(described_class.new(book:, read_status: status(:read)))

      expect(page).to have_css("button[role=menuitemradio][aria-checked=true]", text: "Read")
      expect(page).to have_css("button[aria-label='Reading status for Emma']")
    end
  end
end
