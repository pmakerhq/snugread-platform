require "rails_helper"

RSpec.describe "Reading lists", :library_roots, type: :request do
  let(:user) { create(:user) }
  let(:books) { Array.new(3) { |n| create(:book, title: "Volume #{n + 1}", status: "ready") } }
  let(:list) { create(:reading_list, user: user, name: "Saga order") }
  let(:stranger_list) { create(:reading_list, name: "Theirs") }

  def positions = list.reload.reading_list_items.map { |item| item.book_id }

  it "requires sign in" do
    user
    get reading_lists_path
    expect(response).to redirect_to(new_session_path)
  end

  context "when signed in as the owner" do
    before { sign_in_as(user) }

    it "shows the empty state, then lists with counts" do
      get reading_lists_path
      expect(response.body).to include("No reading lists yet")
      list.add(books.first)
      get reading_lists_path
      expect(response.body).to include("Saga order").and include("1 book")
    end

    it "creates, renames and deletes a list without deleting its books" do # rubocop:disable RSpec/ExampleLength
      post reading_lists_path, params: { reading_list: { name: " Club ", description: "Monthly" } }
      created = user.reading_lists.last
      expect(response).to redirect_to(reading_list_path(created))
      expect(created.name).to eq("Club")

      created.add(books.first)
      patch reading_list_path(created), params: { reading_list: { name: "Book club" } }
      expect(created.reload.name).to eq("Book club")

      expect { delete reading_list_path(created) }.to change(ReadingList, :count).by(-1)
      expect(Book.exists?(books.first.id)).to be(true)
    end

    it "rejects a name differing only by case" do
      list
      post reading_lists_path, params: { reading_list: { name: "SAGA ORDER" } }
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "creates a list from a book and appends the book" do
      post reading_lists_path, params: { reading_list: { name: "Queue" }, book_id: books.first.id }
      expect(response).to redirect_to(book_path(books.first))
      expect(user.reading_lists.find_by!(name: "Queue").books).to eq([ books.first ])
    end

    it "shows the list in order and keeps removed books as unavailable" do
      books.each { |book| list.add(book) }
      books[1].update!(removed_at: Time.current)
      get reading_list_path(list)
      expect(response.body).to include(books[0].title).and include("Unavailable")
    end

    describe "items" do
      before { books.each { |book| list.add(book) } }

      it "appends a book at the end and ignores a duplicate" do
        extra = create(:book, status: "ready")
        post reading_list_items_path(list), params: { book_id: extra.id }
        post reading_list_items_path(list), params: { book_id: extra.id }
        expect(positions).to eq(books.map(&:id) + [ extra.id ])
      end

      it "404s for a book that is not browsable" do
        post reading_list_items_path(list), params: { book_id: create(:book, status: "pending", removed_at: Time.current).id }
        expect(response).to have_http_status(:not_found)
      end

      it "moves to a 1-based position, as sent by the drag and drop controller" do
        item = list.reading_list_items.find_by(book: books.last)
        patch reading_list_item_path(list, item), params: { position: 1 }, as: :turbo_stream
        expect(positions).to eq([ books[2].id, books[0].id, books[1].id ])
        expect(response.body).to include("Moved to position 1")
      end

      it "clamps positions beyond the end and below 1" do
        item = list.reading_list_items.find_by(book: books.first)
        patch reading_list_item_path(list, item), params: { position: 50 }, as: :turbo_stream
        expect(positions.last).to eq(books.first.id)
        patch reading_list_item_path(list, item), params: { position: -4 }, as: :turbo_stream
        expect(positions.first).to eq(books.first.id)
      end

      it "removes an item and closes the gap" do
        item = list.reading_list_items.find_by(book: books[1])
        delete reading_list_item_path(list, item), as: :turbo_stream
        expect(positions).to eq([ books[0].id, books[2].id ])
        expect(list.reading_list_items.pluck(:position)).to eq([ 1, 2 ])
      end

      it "removes an item whose book was removed" do
        books[1].update!(removed_at: Time.current)
        expect { delete reading_list_item_path(list, list.reading_list_items.find_by(book: books[1])) }.to change(ReadingListItem, :count).by(-1)
      end
    end

    describe "up next on the book page" do
      it "offers the next book" do
        books.each { |book| list.add(book) }
        get book_path(books.first)
        expect(response.body).to include("Up next in").and include(books[1].title)
      end
    end
  end

  context "when another user owns the list" do
    before do
      sign_in_as(user)
      stranger_list.add(books.first)
    end

    it "answers 404 on every action" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
      item = stranger_list.reading_list_items.first
      get reading_list_path(stranger_list)
      expect(response).to have_http_status(:not_found)
      get edit_reading_list_path(stranger_list)
      expect(response).to have_http_status(:not_found)
      patch reading_list_path(stranger_list), params: { reading_list: { name: "Mine" } }
      expect(response).to have_http_status(:not_found)
      delete reading_list_path(stranger_list)
      expect(response).to have_http_status(:not_found)
      post reading_list_items_path(stranger_list), params: { book_id: books.last.id }
      expect(response).to have_http_status(:not_found)
      patch reading_list_item_path(stranger_list, item), params: { position: 1 }
      expect(response).to have_http_status(:not_found)
      delete reading_list_item_path(stranger_list, item)
      expect(response).to have_http_status(:not_found)
      expect(stranger_list.reload.reading_list_items.count).to eq(1)
    end
  end
end
