require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/MultipleMemoizedHelpers, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 reading lists" do
  let(:user) { create(:user) }
  let(:plaintext) { ApiToken.generate(user: user, name: "spec").last }
  let(:Authorization) { "Bearer #{plaintext}" }
  let(:headers) { { "Authorization" => "Bearer #{plaintext}" } }
  let(:books) { create_list(:book, 3, status: "ready") }
  let(:reading_list) { create(:reading_list, user: user, name: "Saga").tap { |record| books.first(2).each { |book| record.add(book) } } }

  path "/api/v1/reading_lists" do
    get "List the current user's reading lists changed since a date" do
      operationId "listReadingLists"
      tags "Reading lists"
      description "Ordered by `updated_at, id`. Store `meta.server_time` of the first page as the next `updated_since`. " \
                  "With `updated_since`, deleted reading lists are listed too, as tombstones. A change of books lists the whole reading list again."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :updated_since, in: :query, schema: { type: :string, format: "date-time" }, required: false
      parameter name: :cursor, in: :query, type: :string, required: false, description: "Opaque, from meta.next_cursor"
      parameter name: :per_page, in: :query, type: :integer, required: false, description: "Default 100, clamped to 1..500"
      let(:updated_since) { nil }
      let(:cursor) { nil }
      let(:per_page) { nil }

      response "200", "reading lists" do
        schema "$ref" => "#/components/schemas/ReadingListList"
        let(:updated_since) { 1.minute.ago.iso8601 }
        before do
          reading_list
          create(:reading_list, user: user).destroy!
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

    post "Create a reading list" do
      operationId "createReadingList"
      tags "Reading lists"
      description "Send a `uuid` to retry safely after a lost response: the second request returns the first reading list."
      consumes "application/json"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/ReadingListCreate" }
      let(:uuid) { SecureRandom.uuid }
      let(:payload) { { uuid: uuid, name: "Summer", description: "By the sea" } }

      response "201", "created" do
        schema "$ref" => "#/components/schemas/ReadingList"

        run_test! do |response|
          expect(response.parsed_body).to include("uuid" => uuid, "name" => "Summer", "description" => "By the sea", "book_ids" => [])
          expect(user.reading_lists.sole).to have_attributes(id: response.parsed_body["id"], uuid: uuid)
        end
      end

      response "200", "already created with this uuid: the existing reading list, unchanged" do
        schema "$ref" => "#/components/schemas/ReadingList"
        let!(:existing) { create(:reading_list, user: user, name: "Renamed since", uuid: uuid) }

        run_test! do |response|
          expect(response.parsed_body).to include("id" => existing.id, "name" => "Renamed since")
          expect(user.reading_lists.count).to eq(1)
        end
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "422", "blank, too long or already used name, or invalid uuid" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { create(:reading_list, user: user, name: "summer") }

        run_test! { |response| expect(response.parsed_body.dig("error", "details").keys).to eq([ "name" ]) }
      end

      response "422", "no name", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { name: nil } }

        run_test!
      end

      response "429", "rate limited (120 writes per minute)" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { allow(Api::V1::ReadingListsController.cache_store).to receive(:increment).and_return(121) }

        run_test! { |response| expect(response.parsed_body.dig("error", "code")).to eq("rate_limited") }
      end
    end
  end

  path "/api/v1/reading_lists/{id}" do
    parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }
    let(:id) { reading_list.id }

    patch "Change the name or the description of a reading list" do
      operationId "updateReadingList"
      tags "Reading lists"
      consumes "application/json"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/ReadingListUpdate" }
      let(:payload) { { name: "Winter" } }

      response "200", "the updated reading list" do
        schema "$ref" => "#/components/schemas/ReadingList"

        run_test! { |response| expect(response.parsed_body).to include("name" => "Winter", "book_ids" => books.first(2).map(&:id)) }
      end

      response "200", "null keeps the value, an empty description removes it", document: false do
        schema "$ref" => "#/components/schemas/ReadingList"
        let(:payload) { { name: nil, description: "" } }
        before { reading_list.update!(description: "old") }

        run_test! { |response| expect(response.parsed_body).to include("name" => "Saga", "description" => nil) }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown reading list" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test!
      end

      response "404", "another user's reading list", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { create(:reading_list).id }

        run_test!
      end

      response "422", "blank, too long or already used name" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { name: " " } }

        run_test!
      end
    end

    delete "Delete a reading list" do
      operationId "deleteReadingList"
      tags "Reading lists"
      description "The books stay in their libraries. After a lost response, a 404 means it is already deleted."
      produces "application/json"
      security [ { bearer: [] } ]

      response "204", "deleted" do
        run_test! do
          expect(user.reading_lists.count).to eq(0)
          expect(Book.count).to eq(3)
        end
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown reading list" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test!
      end

      response "404", "another user's reading list", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { create(:reading_list).id }

        run_test!
      end
    end
  end

  path "/api/v1/reading_lists/{reading_list_id}/books/{book_id}" do
    parameter name: :reading_list_id, in: :path, schema: { type: :integer, format: :int64 }
    parameter name: :book_id, in: :path, schema: { type: :integer, format: :int64 }
    let(:reading_list_id) { reading_list.id }
    let(:book_id) { books.last.id }

    put "Add a book to a reading list, or move it" do
      operationId "putReadingListBook"
      tags "Reading lists"
      description "Moving a book shifts the others. Safe to retry."
      consumes "application/json"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/ReadingListBookUpdate" }
      let(:payload) { {} }

      response "200", "the reading list with the book" do
        schema "$ref" => "#/components/schemas/ReadingList"

        run_test! { |response| expect(response.parsed_body["book_ids"]).to eq(books.map(&:id)) }
      end

      response "200", "a book already there is kept once", document: false do
        schema "$ref" => "#/components/schemas/ReadingList"
        let(:book_id) { books.first.id }

        run_test! { |response| expect(response.parsed_body["book_ids"]).to eq(books.first(2).map(&:id)) }
      end

      response "200", "moved first", document: false do
        schema "$ref" => "#/components/schemas/ReadingList"
        let(:book_id) { books.second.id }
        let(:payload) { { position: 1 } }
        before { books.second.update!(removed_at: Time.current) }

        run_test! { |response| expect(response.parsed_body["book_ids"]).to eq([ books.second.id, books.first.id ]) }
      end

      response "200", "added in the middle, or last when the position is too high", document: false do
        schema "$ref" => "#/components/schemas/ReadingList"
        let(:payload) { { position: 2 } }

        run_test! do |response|
          expect(response.parsed_body["book_ids"]).to eq(books.values_at(0, 2, 1).map(&:id))
          reading_list.add(books.first, position: 99)
          expect(reading_list.reload.reading_list_items.pluck(:book_id, :position)).to eq([ [ books[2].id, 1 ], [ books[1].id, 2 ], [ books[0].id, 3 ] ])
        end
      end

      response "422", "position is not an integer" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { position: "first" } }

        run_test! { expect(reading_list.reading_list_items.count).to eq(2) }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown reading list or book" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:book_id) { 0 }

        run_test!
      end

      response "404", "a removed book", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        before { books.last.update!(removed_at: Time.current) }

        run_test!
      end

      response "404", "another user's reading list", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:reading_list_id) { create(:reading_list).id }

        run_test!
      end
    end

    delete "Remove a book from a reading list" do
      operationId "deleteReadingListBook"
      tags "Reading lists"
      description "After a lost response, a 404 means it is already removed."
      produces "application/json"
      security [ { bearer: [] } ]
      let(:book_id) { books.first.id }

      response "204", "removed" do
        before { books.first.update!(removed_at: Time.current) }

        run_test! { expect(reading_list.reload.book_ids).to eq([ books.second.id ]) }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown reading list, or book not in it" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:book_id) { books.last.id }

        run_test!
      end

      response "404", "another user's reading list", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:reading_list_id) { create(:reading_list).tap { _1.add(books.first) }.id }

        run_test!
      end
    end
  end

  describe "incremental sync" do
    it_behaves_like "an incremental sync list", of_a_book: false do
      let(:token_user) { user }
      let(:list_path) { "/api/v1/reading_lists" }
      let(:key) { "id" }
      let(:create_record) { ->(owner) { create(:reading_list, user: owner) } }
    end

    def changed_book_ids
      reading_list.update_columns(updated_at: 1.hour.ago)
      yield
      get "/api/v1/reading_lists", params: { updated_since: 1.minute.ago.iso8601 }, headers: headers
      response.parsed_body["data"].pluck("book_ids")
    end

    it "lists the reading list again when its books change, from the web or with a deleted book", :aggregate_failures do
      first, second, third = books
      sign_in_as(user)

      expect(changed_book_ids { post reading_list_items_path(reading_list), params: { book_id: third.id } }).to eq([ [ first.id, second.id, third.id ] ])
      expect(changed_book_ids { delete reading_list_item_path(reading_list, reading_list.reading_list_items.find_by!(book: first)) }).to eq([ [ second.id, third.id ] ])
      expect(changed_book_ids { second.destroy! }).to eq([ [ third.id ] ])
      reading_list.add(first)
      expect(changed_book_ids { patch reading_list_item_path(reading_list, reading_list.reading_list_items.last), params: { position: 1 } }).to eq([ [ first.id, third.id ] ])
      expect(changed_book_ids { nil }).to be_empty
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/MultipleMemoizedHelpers, RSpec/VariableName
