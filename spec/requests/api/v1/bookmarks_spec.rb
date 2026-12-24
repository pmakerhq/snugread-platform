require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/MultipleMemoizedHelpers, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 bookmarks" do
  let(:user) { create(:user) }
  let(:plaintext) { ApiToken.generate(user: user, name: "spec").last }
  let(:Authorization) { "Bearer #{plaintext}" }
  let(:headers) { { "Authorization" => "Bearer #{plaintext}" } }
  let(:book) { create(:book, status: "ready") }
  let(:locator) { { "href" => "publication.pdf", "locations" => { "position" => 12, "totalProgression" => 0.4 } } }

  path "/api/v1/bookmarks" do
    get "List the current user's bookmarks changed since a date" do
      operationId "listBookmarks"
      tags "Bookmarks"
      description "Ordered by `updated_at, id`. Store `meta.server_time` of the first page as the next `updated_since`. " \
                  "With `updated_since`, deleted bookmarks are listed too, as tombstones."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :updated_since, in: :query, schema: { type: :string, format: "date-time" }, required: false
      parameter name: :cursor, in: :query, type: :string, required: false, description: "Opaque, from meta.next_cursor"
      parameter name: :per_page, in: :query, type: :integer, required: false, description: "Default 100, clamped to 1..500"
      let(:updated_since) { nil }
      let(:cursor) { nil }
      let(:per_page) { nil }

      response "200", "bookmarks" do
        schema "$ref" => "#/components/schemas/BookmarkList"
        let(:updated_since) { 1.minute.ago.iso8601 }
        before do
          create(:bookmark, user: user, book: book)
          create(:bookmark, user: user, book: book).destroy!
        end

        run_test! do |response|
          expect(response.parsed_body["data"].first).to include("book_id" => book.id, "uuid" => nil, "locator" => include("href"))
          expect(response.parsed_body["data"].last.keys).to contain_exactly("id", "deleted", "updated_at")
        end
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "422", "updated_since is not ISO 8601 or is in the future, or the cursor is invalid" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:updated_since) { "yesterday" }

        run_test!
      end
    end

    post "Bookmark a page" do
      operationId "createBookmark"
      tags "Bookmarks"
      description "Send a `uuid` to retry safely after a lost response. A page is bookmarked once: when it already is, the answer is that bookmark, " \
                  "whose `uuid` can differ from the one sent."
      consumes "application/json"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/BookmarkCreate" }
      let(:uuid) { SecureRandom.uuid }
      let(:payload) { { uuid: uuid, book_id: book.id, label: "Best part", locator: locator } }

      response "201", "created" do
        schema "$ref" => "#/components/schemas/Bookmark"

        run_test! do |response|
          expect(response.parsed_body).to include("uuid" => uuid, "book_id" => book.id, "label" => "Best part", "locator" => locator)
          expect(user.bookmarks.sole).to have_attributes(id: response.parsed_body["id"], uuid: uuid)
        end
      end

      response "201", "made offline two days ago", document: false do
        schema "$ref" => "#/components/schemas/Bookmark"
        let(:payload) { super().merge(created_at: 2.days.ago.iso8601) }
        before { book.update!(created_at: 1.month.ago) }

        run_test! { expect(user.bookmarks.sole.created_at).to be_within(5.seconds).of(2.days.ago) }
      end

      response "201", "without a label", document: false do
        schema "$ref" => "#/components/schemas/Bookmark"
        let(:payload) { { book_id: book.id, locator: locator, label: nil } }

        run_test! { |response| expect(response.parsed_body).to include("uuid" => nil, "label" => "Page 12") }
      end

      response "201", "without a label, for a French user", document: false do
        schema "$ref" => "#/components/schemas/Bookmark"
        let(:payload) { { book_id: book.id, locator: { href: "a.xhtml", locations: { progression: 0.5 } } } }
        before { user.update!(locale: "fr") }

        run_test! { |response| expect(response.parsed_body["label"]).to eq("Signet") }
      end

      response "200", "already created with this uuid, or this page is already bookmarked: the existing bookmark, unchanged" do
        schema "$ref" => "#/components/schemas/Bookmark"
        let!(:existing) { create(:bookmark, user: user, book: book, uuid: uuid) }

        run_test! do |response|
          expect(response.parsed_body).to include("id" => existing.id, "label" => "Chapter 1")
          expect(user.bookmarks.count).to eq(1)
        end
      end

      response "200", "the same page bookmarked by another client", document: false do
        schema "$ref" => "#/components/schemas/Bookmark"
        let!(:existing) { create(:bookmark, user: user, book: book, locator: locator) }

        run_test! { |response| expect(response.parsed_body).to include("id" => existing.id, "uuid" => nil) }
      end

      response "400", "book_id is missing" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { super().except(:book_id) }

        run_test!
      end

      response "422", "invalid locator, label or uuid" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { super().merge(locator: { title: "x" }) }

        run_test! { |response| expect(response.parsed_body.dig("error", "details").keys).to eq([ "locator" ]) }
      end

      response "422", "label too long", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { super().merge(label: "x" * 201) }

        run_test! { |response| expect(response.parsed_body.dig("error", "details").keys).to eq([ "label" ]) }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown book, or a book that cannot be opened" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { super().merge(book_id: 0) }

        run_test!
      end

      response "404", "a removed book", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        before { book.update!(removed_at: Time.current) }

        run_test!
      end

      response "429", "rate limited (120 writes per minute)" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { allow(Api::V1::BookmarksController.cache_store).to receive(:increment).and_return(121) }

        run_test! { |response| expect(response.parsed_body.dig("error", "code")).to eq("rate_limited") }
      end
    end
  end

  path "/api/v1/bookmarks/{id}" do
    parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }
    let(:bookmark) { create(:bookmark, user: user, book: book) }
    let(:id) { bookmark.id }

    patch "Rename a bookmark" do
      operationId "updateBookmark"
      tags "Bookmarks"
      consumes "application/json"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/BookmarkUpdate" }
      let(:payload) { { label: "Best part" } }

      response "200", "the updated bookmark" do
        schema "$ref" => "#/components/schemas/Bookmark"

        run_test! { |response| expect(response.parsed_body).to include("id" => bookmark.id, "label" => "Best part") }
      end

      response "200", "an empty label restores the default one", document: false do
        schema "$ref" => "#/components/schemas/Bookmark"
        let(:bookmark) { create(:bookmark, user: user, book: book, label: "Mine") }
        let(:payload) { { label: "" } }

        run_test! { |response| expect(response.parsed_body["label"]).to eq("Chapter 1") }
      end

      response "422", "label too long" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { super().merge(label: "x" * 201) }

        run_test! { |response| expect(response.parsed_body.dig("error", "details").keys).to eq([ "label" ]) }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown bookmark" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test!
      end

      response "404", "another user's bookmark", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:bookmark) { create(:bookmark, book: book) }

        run_test!
      end
    end

    delete "Delete a bookmark" do
      operationId "deleteBookmark"
      tags "Bookmarks"
      description "The deletion then appears in the list. After a lost response, a 404 means it is already deleted."
      produces "application/json"
      security [ { bearer: [] } ]

      response "204", "deleted" do
        run_test! { expect(user.bookmarks.count).to eq(0) }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown bookmark" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test!
      end

      response "404", "another user's bookmark", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:bookmark) { create(:bookmark, book: book) }

        run_test! { expect(bookmark.reload).to be_present }
      end
    end
  end

  describe "incremental sync" do
    it_behaves_like "an incremental sync list" do
      let(:token_user) { user }
      let(:list_path) { "/api/v1/bookmarks" }
      let(:key) { "id" }
      let(:create_record) { ->(owner) { create(:bookmark, user: owner) } }
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/MultipleMemoizedHelpers, RSpec/VariableName
