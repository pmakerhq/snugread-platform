require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/MultipleMemoizedHelpers, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 read statuses" do
  let(:user) { create(:user) }
  let(:plaintext) { ApiToken.generate(user: user, name: "spec").last }
  let(:Authorization) { "Bearer #{plaintext}" }
  let(:headers) { { "Authorization" => "Bearer #{plaintext}" } }
  let(:book) { create(:book, status: "ready") }
  let(:book_id) { book.id }

  path "/api/v1/books/{book_id}/read_status" do
    parameter name: :book_id, in: :path, schema: { type: :integer, format: :int64 }

    get "Read the current user's read status of a book" do
      operationId "getBookReadStatus"
      tags "Read status"
      produces "application/json"
      security [ { bearer: [] } ]

      response "200", "read status" do
        schema "$ref" => "#/components/schemas/ReadStatus"
        before { create(:read_status, user: user, book: book, status: :reading) }

        run_test! { |response| expect(response.parsed_body).to include("book_id" => book.id, "status" => "reading", "source" => "manual", "finished_at" => nil) }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown book, or no read status" do
        schema "$ref" => "#/components/schemas/ApiError"

        run_test!
      end

      response "404", "another user's read status is invisible", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        before { create(:read_status, book: book) }

        run_test!
      end
    end

    put "Set the current user's read status of a book" do
      operationId "updateBookReadStatus"
      tags "Read status"
      description "Reading progress also moves the status forward by itself: to `reading`, then to `read` near the end. " \
                  "The latest choice wins, whatever the order of arrival, and the answer is always the status kept: a tombstone " \
                  "(`deleted: true`) when it was cleared after `chosen_at`. Clearing counts from its arrival: a client that kept " \
                  "both a clear and a later choice only sends the choice."
      consumes "application/json"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/ReadStatusUpdate" }
      let(:payload) { { status: "read" } }

      response "200", "saved" do
        schema "$ref" => "#/components/schemas/ReadStatus"
        before { create(:read_status, user: user, book: book, status: :to_read) }

        run_test! do |response|
          expect(response.parsed_body).to include("book_id" => book.id, "status" => "read", "finished_at" => be_present)
          expect(user.read_statuses.sole).to be_read.and be_manual
        end
      end

      response "200", "a choice made offline", document: false do
        schema "$ref" => "#/components/schemas/ReadStatus"
        let(:book) { create(:book, status: "ready", created_at: 2.years.ago) }
        let(:payload) { { status: "read", chosen_at: 1.year.ago.iso8601(3) } }

        run_test! { |response| expect(response.parsed_body).to include("status" => "read", "finished_at" => payload[:chosen_at]) }
      end

      response "200", "a choice older than the stored one", document: false do
        schema "$ref" => "#/components/schemas/ReadStatus"
        let(:book) { create(:book, status: "ready", created_at: 1.year.ago) }
        let(:payload) { { status: "read", chosen_at: 1.hour.ago.iso8601(3) } }
        before { ReadStatus.set(user: user, book: book, status: :to_read) }

        run_test! { |response| expect(response.parsed_body).to include("status" => "to_read", "finished_at" => nil) }
      end

      response "200", "a choice older than the clearing of the status", document: false do
        schema "$ref" => "#/components/schemas/ReadStatus"
        let(:book) { create(:book, status: "ready", created_at: 1.year.ago) }
        let(:payload) { { status: "read", chosen_at: 1.hour.ago.iso8601(3) } }
        before do
          ReadStatus.set(user: user, book: book, status: :to_read)
          ReadStatus.clear(user: user, book: book)
        end

        run_test! do |response|
          expect(response.parsed_body).to eq("book_id" => book.id, "deleted" => true, "updated_at" => Deletion.sole.deleted_at.iso8601(3))
          expect(user.read_statuses).to be_empty
        end
      end

      response "200", "a time in the future counts as now", document: false do
        schema "$ref" => "#/components/schemas/ReadStatus"
        let(:payload) { { status: "read", chosen_at: 1.day.from_now.iso8601(3) } }

        run_test! { expect(user.read_statuses.sole.finished_at).to be_between(1.minute.ago, Time.current) }
      end

      response "200", "a time before the book counts as its arrival", document: false do
        schema "$ref" => "#/components/schemas/ReadStatus"
        let(:payload) { { status: "read", chosen_at: "2001-01-01T00:00:00Z" } }

        run_test! { expect(user.read_statuses.sole.finished_at).to eq(book.reload.created_at.floor(3)) }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown book" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:book_id) { 0 }

        run_test!
      end

      response "404", "a removed book", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        before { book.update!(removed_at: Time.current) }

        run_test!
      end

      response "422", "unknown status, or chosen_at is not ISO 8601" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { status: "abandoned" } }

        run_test! { expect(user.read_statuses).to be_empty }
      end

      response "422", "chosen_at is not ISO 8601", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { status: "read", chosen_at: "yesterday" } }

        run_test! { expect(user.read_statuses).to be_empty }
      end

      response "429", "rate limited (120 writes per minute)" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { allow(Api::V1::ReadStatusesController.cache_store).to receive(:increment).and_return(121) }

        run_test! { |response| expect(response.parsed_body.dig("error", "code")).to eq("rate_limited") }
      end
    end

    delete "Clear the current user's read status of a book" do
      operationId "deleteBookReadStatus"
      tags "Read status"
      description "Also succeeds when there is no status."
      produces "application/json"
      security [ { bearer: [] } ]

      response "204", "cleared" do
        let!(:foreign) { create(:read_status, book: book) }
        before { create(:read_status, user: user, book: book) }

        run_test! { expect(ReadStatus.all).to contain_exactly(foreign) }
      end

      response "204", "nothing to clear", document: false do
        run_test!
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown book" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:book_id) { 0 }

        run_test!
      end
    end
  end

  path "/api/v1/read_statuses" do
    get "List the current user's read statuses changed since a date" do
      operationId "listReadStatuses"
      tags "Read status"
      description "Ordered by `updated_at, book_id`. Store `meta.server_time` of the first page as the next `updated_since`. " \
                  "With `updated_since`, cleared statuses are listed too, as tombstones."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :updated_since, in: :query, schema: { type: :string, format: "date-time" }, required: false
      parameter name: :cursor, in: :query, type: :string, required: false, description: "Opaque, from meta.next_cursor"
      parameter name: :per_page, in: :query, type: :integer, required: false, description: "Default 100, clamped to 1..500"
      let(:updated_since) { nil }
      let(:cursor) { nil }
      let(:per_page) { nil }

      response "200", "read statuses" do
        schema "$ref" => "#/components/schemas/ReadStatusList"
        before { create(:read_status, user: user, book: book, status: :to_read) }

        run_test! { |response| expect(response.parsed_body["data"]).to contain_exactly(include("book_id" => book.id, "status" => "to_read")) }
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
  end

  describe "incremental sync" do
    it_behaves_like "an incremental sync list" do
      let(:token_user) { user }
      let(:list_path) { "/api/v1/read_statuses" }
      let(:key) { "book_id" }
      let(:create_record) { ->(owner) { create(:read_status, user: owner) } }
    end

    it "lists a status cleared on the web, and only the new one once it is set again", :aggregate_failures do
      since = 1.minute.ago.iso8601
      create(:read_status, user: user, book: book)
      sign_in_as(user)
      delete book_read_status_path(book)

      get "/api/v1/read_statuses", params: { updated_since: since }, headers: headers
      expect(response.parsed_body["data"]).to contain_exactly(include("book_id" => book.id, "deleted" => true))

      ReadStatus.set(user: user, book: book, status: :read)
      get "/api/v1/read_statuses", params: { updated_since: since }, headers: headers
      expect(response.parsed_body["data"]).to contain_exactly(include("book_id" => book.id, "status" => "read"))
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/MultipleMemoizedHelpers, RSpec/VariableName
