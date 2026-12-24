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

    it "looks for the closest books when a description is typed, not for a title" do
      add("The Picture of Dorian Gray", body: "the picture of a man in a house")
      frame = %r{<turbo-frame[^>]*src="/search/closest}

      get search_path(q: "the picture of dorian gray")
      expect(response.body).not_to match(frame)
      expect(response.body).to include("See the closest books")

      get search_path(q: "the picture of a man")
      expect(response.body).to match(frame).and include("Books with all these words")
      get search_path(q: "a portrait that grows old")
      expect(response.body).to match(frame)
      get search_path(q: '"a portrait that grows old"')
      expect(response.body).not_to match(frame)
      expect(response.body).to include("No books match")
      get search_path(q: "picture", closest: 1)
      expect(response.body).to match(frame)
    end

    it "says what matched, escaped" do
      use_embeddings
      add("Moby <b>Dick</b>", description: "A <i>captain</i> hunts a whale & talks <script>alert(1)</script>.", search_indexed_at: Time.current)
      add("Whaling", search_indexed_at: Time.current)
      read_meanings
      get closest_search_path(q: "une baleine blanche")

      expect(response.body).to include("Closest books", "Found by what they are about", "What it is about:", "A captain hunts a whale &amp; talks", "Matched by its title and author")
      expect(response.body).not_to include("<script>alert", "Moby <b>")
    end

    it "marks the words found without a model, and says when there is nothing at all" do
      add("The sea").tap { BookSearchEntry.where(rowid: it.id).update_all(description: "A lighthouse <b>keeper</b>") }
      get closest_search_path(q: "a keeper of some lighthouse", alone: 1)
      expect(response.body).to include("<mark>lighthouse</mark>", "&lt;b&gt;", "Each has some of your words", "No books match “a keeper of some lighthouse”")

      get closest_search_path(q: "zzz qqq", alone: 1)
      expect(response.body).to include("No books match “zzz qqq”").and include("sr-empty")
    end

    it "asks for a session in the frame too" do
      delete session_path
      get closest_search_path(q: "whale")
      expect(response).to redirect_to(new_session_path)
    end
  end
end
