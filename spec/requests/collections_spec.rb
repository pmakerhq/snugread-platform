require "rails_helper"

RSpec.describe "Collections", :library_roots, type: :request do
  let(:user) { create(:user) }
  let(:book) { create(:book, title: "Emma", sort_title: "emma", status: "ready") }
  let(:collection) { create(:collection, user: user, name: "Summer 2026") }

  it "requires sign in" do
    user
    get collections_path
    expect(response).to redirect_to(new_session_path)
  end

  context "when signed in as the owner" do
    before { sign_in_as(user) }

    it "shows the empty state" do
      get collections_path
      expect(response.body).to include("No collections yet")
    end

    it "lists collections with their counts" do
      collection.add(book)
      get collections_path
      expect(response.body).to include("Summer 2026").and include("1 book")
    end

    it "excludes removed books from the card count" do
      collection.add(book)
      book.update!(removed_at: Time.current)
      get collections_path
      expect(response.body).to include("No books")
    end

    it "creates, renames and deletes a collection without deleting its books" do # rubocop:disable RSpec/ExampleLength
      post collections_path, params: { collection: { name: " Favorites ", description: "Best ones" } }
      created = user.collections.last
      expect(response).to redirect_to(collection_path(created))
      expect(created.name).to eq("Favorites")

      created.add(book)
      patch collection_path(created), params: { collection: { name: "Top" } }
      expect(created.reload.name).to eq("Top")

      expect { delete collection_path(created) }.to change(Collection, :count).by(-1)
      expect(Book.exists?(book.id)).to be(true)
      expect(response).to redirect_to(collections_path)
    end

    it "rejects a name differing only by case" do
      collection
      post collections_path, params: { collection: { name: "summer 2026" } }
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("already used")
    end

    it "ignores parameters other than name and description" do
      post collections_path, params: { collection: { name: "Mine", user_id: create(:user).id } }
      expect(Collection.find_by(name: "Mine").user).to eq(user)
    end

    it "shows the books newest-added first, or by title, and hides removed books" do # rubocop:disable RSpec/ExampleLength
      older = create(:book, title: "Zebra", sort_title: "zebra", status: "ready")
      collection.add(older)
      travel(1.minute) { collection.add(book) }
      collection.add(create(:book, title: "Gone", status: "ready", removed_at: Time.current))

      get collection_path(collection)
      expect(response.body).not_to include("Gone")
      expect(response.body.index("Emma")).to be < response.body.index("Zebra")

      get collection_path(collection, sort: "title")
      expect(response.body.index("Emma")).to be < response.body.index("Zebra")
      expect(response.body).to include("2 books").or include("1 book")
    end

    it "shows the empty collection state" do
      get collection_path(collection)
      expect(response.body).to include("This collection is empty").and include("Browse all books")
    end

    describe "adding and removing books" do
      it "adds a book once, however many times" do
        2.times { post collection_books_path(collection), params: { book_id: book.id } }
        expect(collection.collection_books.count).to eq(1)
        expect(response).to redirect_to(book_path(book))
      end

      it "answers with a Turbo Stream replacing the book menu" do
        post collection_books_path(collection), params: { book_id: book.id }, as: :turbo_stream
        expect(response.media_type).to eq("text/vnd.turbo-stream.html")
        expect(response.body).to include(%(target="#{ActionView::RecordIdentifier.dom_id(book, :collections)}")).and include('aria-pressed="true"')
      end

      it "removes a book from the collection page with a stream that drops the card" do
        collection.add(book)
        delete collection_book_path(collection, book), as: :turbo_stream
        expect(collection.collection_books.count).to eq(0)
        expect(response.body).to include('action="remove"').and include(ActionView::RecordIdentifier.dom_id(book, :grid_item))
      end

      it "swaps in the empty state when the last book is removed" do
        collection.add(book)
        delete collection_book_path(collection, book), as: :turbo_stream
        expect(response.body).to include(ActionView::RecordIdentifier.dom_id(collection, :content)).and include("sr-empty")
      end

      it "removes a book from the book page menu" do
        collection.add(book)
        delete collection_book_path(collection, book), params: { from: "book" }, as: :turbo_stream
        expect(response.body).to include('action="replace"').and include('aria-pressed="false"')
      end

      it "returns 404 for a book that is not browsable" do
        post collection_books_path(collection), params: { book_id: create(:book, status: "failed").id }
        expect(response).to have_http_status(:not_found)
      end

      it "returns 404 when removing a book that is not in the collection" do
        delete collection_book_path(collection, book)
        expect(response).to have_http_status(:not_found)
      end

      it "creates a collection and adds the book in one step" do
        expect { post collections_path, params: { book_id: book.id, collection: { name: "To lend" } }, as: :turbo_stream }
          .to change(user.collections, :count).by(1)
        expect(user.collections.last.books).to contain_exactly(book)
        expect(response.body).to include("To lend")
      end

      it "reports a duplicate name from the book menu" do
        collection
        post collections_path, params: { book_id: book.id, collection: { name: "summer 2026" } }, as: :turbo_stream
        expect(response).to have_http_status(:unprocessable_content)
        expect(response.body).to include("already used")
      end
    end

    it "shows on the book page which of my collections contain the book" do
      collection.add(book)
      create(:collection, user: user, name: "Other")
      get book_path(book)
      expect(response.body).to include("In your collections:").and include(collection_path(collection))
    end
  end

  context "with another user's collection" do
    let(:other) { create(:user) }
    let(:theirs) { create(:collection, user: other) }

    [ :user, :admin ].each do |kind|
      context "when #{kind == :admin ? "an admin" : "a member"}" do
        before do
          theirs
          sign_in_as(kind == :admin ? create(:user, :admin) : user)
        end

        it "returns 404 on every action" do # rubocop:disable RSpec/ExampleLength
          get collection_path(theirs)
          expect(response).to have_http_status(:not_found)
          get edit_collection_path(theirs)
          expect(response).to have_http_status(:not_found)
          patch collection_path(theirs), params: { collection: { name: "Hijacked" } }
          expect(response).to have_http_status(:not_found)
          delete collection_path(theirs)
          expect(response).to have_http_status(:not_found)
          post collection_books_path(theirs), params: { book_id: book.id }
          expect(response).to have_http_status(:not_found)
          theirs.add(book)
          delete collection_book_path(theirs, book)
          expect(response).to have_http_status(:not_found)
          expect(theirs.reload.name).not_to eq("Hijacked")
          expect(theirs.collection_books.count).to eq(1)
        end

        it "does not list it" do
          get collections_path
          expect(response.body).not_to include(theirs.name)
        end
      end
    end
  end
end
