require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/MultipleMemoizedHelpers, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 collections" do
  let(:user) { create(:user) }
  let(:plaintext) { ApiToken.generate(user: user, name: "spec").last }
  let(:Authorization) { "Bearer #{plaintext}" }
  let(:headers) { { "Authorization" => "Bearer #{plaintext}" } }
  let(:books) { create_list(:book, 3, status: "ready") }
  let(:collection) { create(:collection, user: user, name: "Saga").tap { |record| books.first(2).each { |book| record.add(book) } } }

  path "/api/v1/collections" do
    get "List the current user's collections changed since a date" do
      operationId "listCollections"
      tags "Collections"
      description "Ordered by `updated_at, id`. Store `meta.server_time` of the first page as the next `updated_since`. " \
                  "With `updated_since`, deleted collections are listed too, as tombstones. A change of books lists the whole collection again."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :updated_since, in: :query, schema: { type: :string, format: "date-time" }, required: false
      parameter name: :cursor, in: :query, type: :string, required: false, description: "Opaque, from meta.next_cursor"
      parameter name: :per_page, in: :query, type: :integer, required: false, description: "Default 100, clamped to 1..500"
      let(:updated_since) { nil }
      let(:cursor) { nil }
      let(:per_page) { nil }

      response "200", "collections" do
        schema "$ref" => "#/components/schemas/CollectionList"
        let(:updated_since) { 1.minute.ago.iso8601 }
        before do
          collection
          create(:collection, user: user).destroy!
        end

        run_test! do |response|
          expect(response.parsed_body["data"].first).to include("name" => "Saga", "uuid" => nil, "description" => nil, "book_ids" => books.first(2).map(&:id))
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

    post "Create a collection" do
      operationId "createCollection"
      tags "Collections"
      description "Send a `uuid` to retry safely after a lost response: the second request returns the first collection."
      consumes "application/json"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/CollectionCreate" }
      let(:uuid) { SecureRandom.uuid }
      let(:payload) { { uuid: uuid, name: "Summer", description: "By the sea" } }

      response "201", "created" do
        schema "$ref" => "#/components/schemas/Collection"

        run_test! do |response|
          expect(response.parsed_body).to include("uuid" => uuid, "name" => "Summer", "description" => "By the sea", "book_ids" => [])
          expect(user.collections.sole).to have_attributes(id: response.parsed_body["id"], uuid: uuid)
        end
      end

      response "200", "already created with this uuid: the existing collection, unchanged" do
        schema "$ref" => "#/components/schemas/Collection"
        let!(:existing) { create(:collection, user: user, name: "Renamed since", uuid: uuid) }

        run_test! do |response|
          expect(response.parsed_body).to include("id" => existing.id, "name" => "Renamed since")
          expect(user.collections.count).to eq(1)
        end
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "422", "blank, too long or already used name, or invalid uuid" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { create(:collection, user: user, name: "summer") }

        run_test! { |response| expect(response.parsed_body.dig("error", "details").keys).to eq([ "name" ]) }
      end

      response "422", "no name", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { name: nil } }

        run_test!
      end

      response "429", "rate limited (120 writes per minute)" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { allow(Api::V1::CollectionsController.cache_store).to receive(:increment).and_return(121) }

        run_test! { |response| expect(response.parsed_body.dig("error", "code")).to eq("rate_limited") }
      end
    end
  end

  path "/api/v1/collections/{id}" do
    parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }
    let(:id) { collection.id }

    patch "Change the name or the description of a collection" do
      operationId "updateCollection"
      tags "Collections"
      consumes "application/json"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/CollectionUpdate" }
      let(:payload) { { name: "Winter" } }

      response "200", "the updated collection" do
        schema "$ref" => "#/components/schemas/Collection"

        run_test! { |response| expect(response.parsed_body).to include("name" => "Winter", "book_ids" => books.first(2).map(&:id)) }
      end

      response "200", "null keeps the value, an empty description removes it", document: false do
        schema "$ref" => "#/components/schemas/Collection"
        let(:payload) { { name: nil, description: "" } }
        before { collection.update!(description: "old") }

        run_test! { |response| expect(response.parsed_body).to include("name" => "Saga", "description" => nil) }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown collection" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test!
      end

      response "404", "another user's collection", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { create(:collection).id }

        run_test!
      end

      response "422", "blank, too long or already used name" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { name: " " } }

        run_test!
      end
    end

    delete "Delete a collection" do
      operationId "deleteCollection"
      tags "Collections"
      description "The books stay in their libraries. After a lost response, a 404 means it is already deleted."
      produces "application/json"
      security [ { bearer: [] } ]

      response "204", "deleted" do
        run_test! do
          expect(user.collections.count).to eq(0)
          expect(Book.count).to eq(3)
        end
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown collection" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test!
      end

      response "404", "another user's collection", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { create(:collection).id }

        run_test!
      end
    end
  end

  path "/api/v1/collections/{collection_id}/books/{book_id}" do
    parameter name: :collection_id, in: :path, schema: { type: :integer, format: :int64 }
    parameter name: :book_id, in: :path, schema: { type: :integer, format: :int64 }
    let(:collection_id) { collection.id }
    let(:book_id) { books.last.id }

    put "Add a book to a collection" do
      operationId "addCollectionBook"
      tags "Collections"
      description "Also succeeds when the book is already in it."
      produces "application/json"
      security [ { bearer: [] } ]

      response "200", "the collection with the book" do
        schema "$ref" => "#/components/schemas/Collection"

        run_test! { |response| expect(response.parsed_body["book_ids"]).to eq(books.map(&:id)) }
      end

      response "200", "a book already there is kept once", document: false do
        schema "$ref" => "#/components/schemas/Collection"
        let(:book_id) { books.first.id }

        run_test! { |response| expect(response.parsed_body["book_ids"]).to eq(books.first(2).map(&:id)) }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown collection or book" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:book_id) { 0 }

        run_test!
      end

      response "404", "a removed book", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        before { books.last.update!(removed_at: Time.current) }

        run_test!
      end

      response "404", "another user's collection", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:collection_id) { create(:collection).id }

        run_test!
      end
    end

    delete "Remove a book from a collection" do
      operationId "deleteCollectionBook"
      tags "Collections"
      description "After a lost response, a 404 means it is already removed."
      produces "application/json"
      security [ { bearer: [] } ]
      let(:book_id) { books.first.id }

      response "204", "removed" do
        before { books.first.update!(removed_at: Time.current) }

        run_test! { expect(collection.reload.book_ids).to eq([ books.second.id ]) }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown collection, or book not in it" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:book_id) { books.last.id }

        run_test!
      end

      response "404", "another user's collection", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:collection_id) { create(:collection).tap { _1.add(books.first) }.id }

        run_test!
      end
    end
  end

  describe "incremental sync" do
    it_behaves_like "an incremental sync list", of_a_book: false do
      let(:token_user) { user }
      let(:list_path) { "/api/v1/collections" }
      let(:key) { "id" }
      let(:create_record) { ->(owner) { create(:collection, user: owner) } }
    end

    def changed_book_ids
      collection.update_columns(updated_at: 1.hour.ago)
      yield
      get "/api/v1/collections", params: { updated_since: 1.minute.ago.iso8601 }, headers: headers
      response.parsed_body["data"].pluck("book_ids")
    end

    it "gives the books in the order they were added", :aggregate_failures do
      other = create(:collection, user: user)
      books.reverse_each { other.add(_1) }
      get "/api/v1/collections", headers: headers
      expect(response.parsed_body["data"].find { _1["id"] == other.id }["book_ids"]).to eq(books.reverse.map(&:id))
    end

    it "lists the collection again when its books change, from the web or with a deleted book", :aggregate_failures do
      first, second, third = books
      sign_in_as(user)

      expect(changed_book_ids { post collection_books_path(collection), params: { book_id: third.id } }).to eq([ [ first.id, second.id, third.id ] ])
      expect(changed_book_ids { delete collection_book_path(collection, first) }).to eq([ [ second.id, third.id ] ])
      expect(changed_book_ids { second.destroy! }).to eq([ [ third.id ] ])
      expect(collection.reload.collection_books_count).to eq(1)
      expect(changed_book_ids { nil }).to be_empty
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/MultipleMemoizedHelpers, RSpec/VariableName
