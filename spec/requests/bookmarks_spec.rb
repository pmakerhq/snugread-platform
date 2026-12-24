require "rails_helper"

RSpec.describe "Bookmarks" do
  let(:user) { create(:user) }
  let(:book) { create(:book, status: "ready") }
  let(:locator) { { "href" => "ch2.xhtml", "title" => "Chapter 2", "locations" => { "totalProgression" => 0.4, "cfi" => "epubcfi(/6/6)" } } }
  let(:json) { { "CONTENT_TYPE" => "application/json", "ACCEPT" => "text/vnd.turbo-stream.html" } }

  it "redirects to sign-in when signed out" do
    create(:user)
    post book_bookmarks_path(book), params: { locator: locator }.to_json, headers: json
    expect(response).to redirect_to(new_session_path)
  end

  context "when signed in" do
    before { sign_in_as(user) }

    it "lists only the user's bookmarks of the book in reading order" do
      later = create(:bookmark, user: user, book: book, label: "Later", locator: { "href" => "a", "locations" => { "totalProgression" => 0.9 } })
      earlier = create(:bookmark, user: user, book: book, label: "Earlier", locator: { "href" => "a", "locations" => { "totalProgression" => 0.1 } })
      create(:bookmark, book: book, label: "Someone else")
      create(:bookmark, user: user, label: "Other book")

      get book_bookmarks_path(book)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("turbo-frame id=\"bookmarks\"")
      expect(response.body.index(earlier.label)).to be < response.body.index(later.label)
      expect(response.body).not_to include("Someone else", "Other book")
    end

    it "creates a bookmark with the default label and answers with the list as a Turbo Stream" do
      expect { post book_bookmarks_path(book), params: { locator: locator }.to_json, headers: json }.to change(user.bookmarks, :count).by(1)

      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq("text/vnd.turbo-stream.html")
      expect(response.body).to include('action="replace" target="bookmarks"', "Chapter 2")
      expect(user.bookmarks.sole).to have_attributes(book: book, locator: locator, label: "Chapter 2")
    end

    it "keeps the time and the uuid of a bookmark made offline, and deletes it by uuid" do
      book.update!(created_at: 1.month.ago)
      uuid = SecureRandom.uuid
      device = json.merge("Accept" => "application/json")
      2.times { post book_bookmarks_path(book), params: { locator:, uuid:, created_at: 2.days.ago.iso8601 }.to_json, headers: device }
      expect(response).to have_http_status(:created)
      expect(user.bookmarks.sole).to have_attributes(uuid:, created_at: be_within(5.seconds).of(2.days.ago))

      delete "/books/#{book.id}/bookmarks/#{uuid}", headers: device
      expect(response).to have_http_status(:no_content)
      expect(user.bookmarks).to be_none
    end

    it "does not create a second bookmark on the same page" do
      post book_bookmarks_path(book), params: { locator: locator }.to_json, headers: json
      expect { post book_bookmarks_path(book), params: { locator: locator }.to_json, headers: json }.not_to change(Bookmark, :count)
      expect(response).to have_http_status(:ok)
    end

    it "answers 422 on an invalid or oversized locator and a malformed body" do
      [ "text", {}, { href: "a", title: "x" * 11_000 } ].each do |bad|
        post book_bookmarks_path(book), params: { locator: bad }.to_json, headers: json
        expect(response).to have_http_status(:unprocessable_content)
      end
      post book_bookmarks_path(book), params: "{oops", headers: json
      expect(response).to have_http_status(:unprocessable_content)
      expect(Bookmark.count).to eq(0)
    end

    it "renames a bookmark and restores the default label when blank" do
      bookmark = create(:bookmark, user: user, book: book)
      patch book_bookmark_path(book, bookmark), params: { bookmark: { label: "Best part" } }, headers: { "ACCEPT" => "text/vnd.turbo-stream.html" }
      expect(response.body).to include('action="replace"', "Best part")
      expect(bookmark.reload.label).to eq("Best part")

      patch book_bookmark_path(book, bookmark), params: { bookmark: { label: " " } }, headers: { "ACCEPT" => "text/vnd.turbo-stream.html" }
      expect(bookmark.reload.label).to eq("Chapter 1")
    end

    it "refuses a label over 200 characters" do
      bookmark = create(:bookmark, user: user, book: book)
      patch book_bookmark_path(book, bookmark), params: { bookmark: { label: "x" * 201 } }
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "shows the rename form" do
      bookmark = create(:bookmark, user: user, book: book)
      get edit_book_bookmark_path(book, bookmark)
      expect(response.body).to include("<form", "turbo-frame id=\"row_bookmark_#{bookmark.id}\"")
    end

    it "deletes a bookmark" do
      bookmark = create(:bookmark, user: user, book: book)
      expect { delete book_bookmark_path(book, bookmark), headers: { "ACCEPT" => "text/vnd.turbo-stream.html" } }.to change(Bookmark, :count).by(-1)
      expect(response.body).to include("No bookmarks yet")
    end

    it "answers 404 for another user's bookmark on every action" do
      other = create(:bookmark, book: book)

      get edit_book_bookmark_path(book, other)
      expect(response).to have_http_status(:not_found)
      patch book_bookmark_path(book, other), params: { bookmark: { label: "Mine now" } }
      expect(response).to have_http_status(:not_found)
      expect { delete book_bookmark_path(book, other) }.not_to change(Bookmark, :count)
      expect(response).to have_http_status(:not_found)
      expect(other.reload.label).to eq("Chapter 1")
    end

    it "answers 404 for a book that is not browsable" do
      get book_bookmarks_path(create(:book, status: "missing"))
      expect(response).to have_http_status(:not_found)
    end
  end

  describe "reader deep link" do
    let(:book) { create(:book, status: "ready", format: "epub") }

    before { sign_in_as(user) }

    it "opens at the bookmark's locator" do
      bookmark = create(:bookmark, user: user, book: book, locator: locator)
      get book_reader_path(book, bookmark: bookmark.id)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include(ERB::Util.html_escape(locator.to_json))
    end

    it "is a 404 for another user's bookmark" do
      get book_reader_path(book, bookmark: create(:bookmark, book: book).id)
      expect(response).to have_http_status(:not_found)
    end
  end
end
