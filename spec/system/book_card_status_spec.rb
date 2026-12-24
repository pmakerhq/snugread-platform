require "rails_helper"

RSpec.describe "Status of a book on its card", type: :system do
  let!(:user) { create(:user, :admin, locale: "fr") }
  let(:library) { create(:library, name: "Romans") }

  before do
    %w[ enriching extracting_cover organizing repairing ].each_with_index do |state, index|
      create(:book, library:, title: "Livre #{index}", status: :ready, relative_path: "#{index}.epub").update_columns(activity: state)
    end
  end

  [ 390, 768 ].each do |width|
    it "keeps the longest French label inside the card at #{width}px" do
      page.current_window.resize_to(width, 900)
      visit new_session_path
      fill_in "Email address", with: user.email_address
      fill_in "Password", with: AuthenticationHelpers::PASSWORD
      click_button "Sign in"
      expect(page).to have_css(".sr-book .sr-pill", text: "Recherche des métadonnées")

      visit library_path(library.slug)
      expect(page).to have_css(".sr-book .sr-pill", text: "Recherche des métadonnées")
      expect(page.evaluate_script("document.documentElement.scrollWidth - innerWidth")).to be <= 0
      overflowing = page.evaluate_script("[...document.querySelectorAll('.sr-book .sr-pill')].filter(p => p.getBoundingClientRect().right > p.closest('.sr-book').getBoundingClientRect().right + 1).length")
      expect(overflowing).to eq(0)
    end
  end
end
