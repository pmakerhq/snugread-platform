require "rails_helper"

RSpec.describe "Book filters, saved filters and shelves", :library_roots, type: :request do
  let(:user) { create(:user) }
  let(:other_user) { create(:user) }
  let(:french) { create(:book, title: "Emma", sort_title: "emma", language: "fr", format: "epub", status: "ready") }

  before do
    create(:book, title: "Zorro", sort_title: "zorro", language: "en", format: "pdf", status: "ready")
    french
  end

  describe "GET /books" do
    it "requires sign in" do
      user
      get books_path
      expect(response).to redirect_to(new_session_path)
    end

    context "when signed in" do
      before { sign_in_as(user) }

      it "lists every browsable book" do
        get books_path
        expect(response.body).to include("Emma").and include("Zorro").and include("2 books")
      end

      it "filters and sorts from plain GET params" do # rubocop:disable RSpec/MultipleExpectations
        get books_path, params: { language: "fr", sort: "added", direction: "desc" }
        expect(response.body).to include("Emma").and include("1 book").and include("Remove filter: Language: fr")
        expect(response.body).not_to include("Zorro")
      end

      it "shows a removable chip for each bound, the years and the tag" do
        french.tags << Tag.create!(name: "Classic")
        french.update_columns(published_on: "1815-01-01")
        get books_path, params: { added_since: "2020-01-01", added_until: Date.current.iso8601, published_from: 1800, published_to: 1820, tag_id: Tag.last.id }
        expect(response.body).to include("Emma").and include("1 book").and include("Remove filter: Added until:")
          .and include("Remove filter: Published from: 1800").and include("Remove filter: Published until: 1820").and include("Remove filter: Tag: Classic")
      end

      it "shows the empty state with a way out" do
        get books_path, params: { language: "de" }
        expect(response.body).to include("No books match these filters").and include("Clear filters")
      end

      it "never errors on invalid params" do # rubocop:disable RSpec/ExampleLength
        get books_path, params: { sort: "drop_table", formats: %w[ exe ], added_since: "nope", library_ids: "x", author_id: { a: 1 }, direction: [ "x" ], page: "-3" }
        expect(response).to have_http_status(:ok)
        get books_path, params: { filter: "nope", language: [ "fr" ], formats: "epub", has_cover: "wat" }
        expect(response).to have_http_status(:ok)
      end

      it "notes filters that reference deleted records" do
        get books_path, params: { author_id: 0 }
        expect(response.body).to include("Some filters no longer apply.")
      end

      it "gives another user the same results from the same URL" do
        get books_path, params: { language: "fr" }
        mine = response.body[/\d+ books?/]
        delete session_path
        sign_in_as(other_user)
        get books_path, params: { language: "fr" }
        expect(response.body[/\d+ books?/]).to eq(mine)
      end
    end
  end

  describe "saved filters" do
    before { sign_in_as(user) }

    it "saves the current filter under a name, sanitized" do # rubocop:disable RSpec/MultipleExpectations
      post saved_filters_path, params: { saved_filter: { name: " French " }, filter: { language: "fr", sort: "drop_table", evil: "1" } }
      saved = user.saved_filters.last
      expect(saved.name).to eq("French")
      expect(saved.params).to eq("language" => "fr")
      expect(response).to redirect_to(books_path("language" => "fr"))
    end

    it "offers a rename when the name is taken" do
      create(:saved_filter, user: user, name: "French")
      post saved_filters_path, params: { saved_filter: { name: "french" }, filter: { language: "fr" } }
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("already used").and include("Saved filters")
    end

    it "redirects a saved filter to the books page with its params" do
      saved = create(:saved_filter, user: user, params: { "language" => "fr", "formats" => [ "epub" ] })
      get saved_filter_path(saved)
      expect(response).to redirect_to(books_path("language" => "fr", "formats" => [ "epub" ]))
    end

    it "lists, renames and deletes" do # rubocop:disable RSpec/MultipleExpectations
      saved = create(:saved_filter, user: user, name: "Old")
      get saved_filters_path
      expect(response.body).to include("Old")
      patch saved_filter_path(saved), params: { saved_filter: { name: "New" } }
      expect(saved.reload.name).to eq("New")
      delete saved_filter_path(saved)
      expect(SavedFilter.exists?(saved.id)).to be(false)
    end

    it "keeps the rename form open on a duplicate name" do
      create(:saved_filter, user: user, name: "Taken")
      saved = create(:saved_filter, user: user, name: "Mine")
      patch saved_filter_path(saved), params: { saved_filter: { name: "taken" } }
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "hides other users' filters" do # rubocop:disable RSpec/MultipleExpectations
      theirs = create(:saved_filter, user: other_user, name: "Secret")
      get saved_filter_path(theirs)
      expect(response).to have_http_status(:not_found)
      patch saved_filter_path(theirs), params: { saved_filter: { name: "Mine" } }
      expect(response).to have_http_status(:not_found)
      delete saved_filter_path(theirs)
      expect(response).to have_http_status(:not_found)
      get books_path
      expect(response.body).not_to include("Secret")
    end

    it "lists own filters in the sidebar" do
      create(:saved_filter, user: user, name: "French comics")
      get books_path
      expect(response.body).to include("French comics")
    end
  end

  describe "GET /shelves/:id" do
    before { sign_in_as(user) }

    it "lists a smart shelf" do
      get shelf_path("no_cover")
      expect(response.body).to include("No cover").and include("Emma")
    end

    it "shows an empty state" do
      get shelf_path("incomplete_series")
      expect(response.body).to include("No series with missing volumes")
    end

    it "404s on an unknown shelf" do
      get shelf_path("nope")
      expect(response).to have_http_status(:not_found)
    end
  end
end
