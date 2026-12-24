require "rails_helper"

RSpec.describe "Tonight", :library_roots, type: :request do
  let!(:user) { create(:user) }
  let(:library) { create(:library, name: "Novels") }
  let!(:emma) { create(:book, library:, title: "Emma", status: "ready", word_count: 5_000, created_at: 1.day.ago) }
  let!(:persuasion) { create(:book, library:, title: "Persuasion", status: "ready", word_count: 80_000, created_at: 2.days.ago) }

  def suggested = Nokogiri::HTML(response.body).at_css("#tonight_book")&.text

  it "needs a signed-in user" do
    [ [ :get, tonight_path ], [ :post, tonight_refusals_path(book_id: emma.id) ], [ :delete, tonight_refusals_path ] ].each do |verb, path|
      public_send(verb, path)
      expect(response).to redirect_to(new_session_path)
    end
  end

  context "when signed in" do
    before { sign_in_as(user) }

    it "tops the page of the only library, not its frames" do
      get library_path(library.slug)
      expect(suggested).to eq("Emma")

      get library_path(library.slug, page: 1), headers: { "Turbo-Frame" => "library_books" }
      expect(suggested).to be_nil
    end

    it "tops the home page when there are several libraries, and no page of a single one" do
      create(:library, name: "Comics")
      get root_path
      expect(suggested).to eq("Emma")

      get library_path(library.slug)
      expect(suggested).to be_nil
    end

    it "stays out of an empty library" do
      Book.destroy_all
      get library_path(library.slug)
      expect(response.body).not_to include("Tonight")

      get tonight_path
      expect(response.body).to include("No book to suggest yet")
    end

    it "replaces a refused book for this user only, and brings it back" do
      post tonight_refusals_path, params: { book_id: emma.id, time_zone: "Europe/Paris" }
      follow_redirect!
      expect(suggested).to eq("Persuasion")
      expect(TonightRefusal.pluck(:user_id, :book_id)).to eq([ [ user.id, emma.id ] ])

      post tonight_refusals_path, params: { book_id: persuasion.id, time_zone: "Nowhere" }
      follow_redirect!
      expect(response.body).to include("That&#39;s all for today").and include("Bring them back")

      delete tonight_refusals_path
      follow_redirect!
      expect(suggested).to eq("Emma")
    end

    it "refuses no unknown or removed book" do
      emma.update_columns(removed_at: Time.current)
      post tonight_refusals_path, params: { book_id: emma.id }
      expect(response).to have_http_status(:not_found)
    end

    it "answers with what fits, and says when a time is an average" do
      get tonight_path(minutes: 25)
      expect(response.body).to include("The whole book", "about 20 min", "average pace")

      get tonight_path(minutes: 15)
      expect(response.body).to include("About 15 pages")
    end

    it "ignores a time it does not offer" do
      get tonight_path(minutes: "99999")
      expect(response).to have_http_status(:ok)
      expect(response.body).not_to include("The whole book")
    end

    it "escapes titles in reasons" do
      create(:reading_list, user:, name: "<b>Club</b>").add(persuasion)
      get tonight_path
      expect(response.body).to include("&lt;b&gt;Club&lt;/b&gt;")
    end
  end
end
