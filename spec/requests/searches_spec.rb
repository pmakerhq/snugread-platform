require "rails_helper"

RSpec.describe "Search", :library_roots do
  let(:library) { create(:library) }

  def add(title, body: "", **attrs)
    create(:book, library: library, status: "ready", title: title, **attrs).tap do |book|
      BookSearchEntry.replace(book.id, { "title" => title, "authors" => nil, "series" => nil, "description" => nil, "subjects" => nil }, body: body)
    end
  end

  it "requires a signed-in user" do
    create(:user)
    get search_path(q: "x")
    expect(response).to redirect_to(new_session_path)
  end

  context "when signed in" do
    before { sign_in_as(create(:user)) }

    it "shows a prompt for an empty query" do
      get search_path
      expect(response.body).to include("Search your library")
    end

    it "finds a book by a phrase from its text with a highlighted snippet" do
      add("Tale", body: "Meanwhile the lighthouse keeper whistled a tune.")
      get search_path(q: '"keeper whistled"')

      expect(response.body).to include("<mark>keeper whistled</mark>").and include("1 book found")
    end

    it "escapes untrusted text outside the mark tags" do
      add("Tale", body: "before <script>alert(1)</script> whale after")
      get search_path(q: "whale")

      expect(response.body).to include("&lt;script&gt;alert(1)&lt;/script&gt;")
      expect(response.body).not_to include("<script>alert(1)")
    end

    it "escapes the query in the empty state" do
      get search_path(q: "<script>zzz</script>")
      expect(response.body).not_to include("<script>zzz")
      expect(response.body).to include("No books match")
    end

    it "excludes removed and unreadable books" do
      add("Gone whale", removed_at: Time.current)
      add("Broken whale", status: "failed")
      add("Fine whale")
      get search_path(q: "whale")

      expect(response.body).to include("Fine whale").and include("1 book found")
      expect(response.body).not_to include("Gone whale")
      expect(response.body).not_to include("Broken whale")
    end

    it "answers 200 for any input" do
      add("Tale")
      [ '"', "*", "-", "NEAR(", "a AND", "(", '""', "title:x", "%", "'; DROP TABLE books;--" ].each do |q|
        get search_path(q: q)
        expect(response).to have_http_status(:ok), q
      end
      expect(Book.count).to eq(1)
    end

    it "paginates" do
      21.times { |i| add("Whale #{i}") }
      get search_path(q: "whale")
      expect(response.body).to include("21 books found").and include("page=2")
      get search_path(q: "whale", page: 2)
      expect(response).to have_http_status(:ok)
    end

    it "rate limits to 60 requests a minute" do
      60.times { get search_path(q: "x") }
      expect(response).to have_http_status(:ok)
      get search_path(q: "x")
      expect(response).to have_http_status(:too_many_requests)
    end
  end
end
