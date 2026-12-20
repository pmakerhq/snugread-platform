require "rails_helper"

RSpec.describe "Review queue", :backup_root, :library_roots, type: :system do
  let(:library) { create(:library) }
  let!(:emma) { create(:book, library:, title: "emma", status: "ready", metadata_sources: { "title" => "path" }, ai_suggestion: { "title" => "Emma", "authors" => [ "Jane Austen" ], "confidence" => "high" }) }
  let!(:persuasion) { create(:book, library:, title: "persuasion", status: "ready", metadata_sources: { "title" => "path" }, ai_suggestion: { "title" => "Persuasion", "authors" => [ "Jane Austen" ] }) }

  before do
    admin = create(:user, :admin)
    visit new_session_path
    fill_in "Email address", with: admin.email_address
    fill_in "Password", with: AuthenticationHelpers::PASSWORD
    click_button "Sign in"
    open_account_menu
    click_link "Review queue", match: :first
  end

  it "answers suggestions from the keyboard: j and k move, a accepts, r rejects" do
    expect(page).to have_css("h1", text: "Review queue")
    find("body").send_keys("j")
    expect(page).to have_css("##{ActionView::RecordIdentifier.dom_id(emma, :review)}:focus")

    find("body").send_keys("a")
    expect(page).to have_no_css("##{ActionView::RecordIdentifier.dom_id(emma, :review)}")
    expect(page).to have_css("##{ActionView::RecordIdentifier.dom_id(persuasion, :review)}:focus")
    expect(emma.reload).to have_attributes(title: "Emma", ai_suggestion: nil)

    find("body").send_keys("r")
    expect(page).to have_content("Nothing to review")
    expect(persuasion.reload).to have_attributes(title: "persuasion", ai_suggestion: nil)
  end

  it "shows the clicked button busy, with a spinner, until the server answers" do
    gate = Queue.new
    allow(Books::Review).to receive(:accept).and_wrap_original { |original, *args| gate.pop && original.call(*args) }
    card = "##{ActionView::RecordIdentifier.dom_id(emma, :review)}"

    within(card) { click_button "Accept" }

    within(card) do
      expect(page).to have_css("button[aria-busy='true'][disabled]", text: "Accept")
      expect(page).to have_css("button[aria-busy='true'] > svg.sr-btn__spinner", visible: :visible)
      expect(page).to have_no_css("button[aria-busy='true'] > svg.sr-btn__spinner + svg", visible: :visible)
      expect(page).to have_button("Reject", disabled: false)
    end

    gate << true
    expect(page).to have_no_css(card)
  end
end
