require "swagger_helper"
# rubocop:disable RSpec/ScatteredSetup, RSpec/MultipleMemoizedHelpers, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 reading progress" do
  let(:user) { create(:user) }
  let(:plaintext) { ApiToken.generate(user: user, name: "spec").last }
  let(:Authorization) { "Bearer #{plaintext}" }
  let(:headers) { { "Authorization" => "Bearer #{plaintext}" } }
  let(:book) { create(:book, status: "ready") }
  let(:book_id) { book.id }
  let(:locator) { { "href" => "ch1.xhtml", "locations" => { "totalProgression" => 0.42, "cfi" => "epubcfi(/6/2)" } } }

  path "/api/v1/books/{book_id}/progress" do
    parameter name: :book_id, in: :path, schema: { type: :integer, format: :int64 }

    get "Read the current user's progress for a book" do
      operationId "getBookProgress"
      tags "Progress"
      produces "application/json"
      security [ { bearer: [] } ]

      response "200", "progress" do
        schema "$ref" => "#/components/schemas/Progress"
        before { create(:reading_progress, user: user, book: book, locator: locator, percentage: 0.42, device_name: "Pixel 8") }

        run_test! { |response| expect(response.parsed_body).to include("book_id" => book.id, "percentage" => 0.42, "device_name" => "Pixel 8", "locator" => locator) }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown book, or no progress yet" do
        schema "$ref" => "#/components/schemas/ApiError"

        run_test!
      end

      response "404", "another user's progress is invisible", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        before { create(:reading_progress, book: book) }

        run_test!
      end
    end

    put "Save the current user's progress for a book (the position read last wins)" do
      operationId "updateBookProgress"
      tags "Progress"
      consumes "application/json"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/ProgressUpdate" }
      let(:payload) { { locator: locator, percentage: 0.42, device_name: "Pixel 8" } }

      response "200", "saved" do
        schema "$ref" => "#/components/schemas/Progress"

        run_test! do |response|
          expect(response.parsed_body).to include("book_id" => book.id, "percentage" => 0.42, "device_name" => "Pixel 8")
          expect(user.reading_progresses.sole.locator).to eq(locator)
          expect(user.reading_sessions.sole).to have_attributes(book: book, device_name: "Pixel 8")
        end
      end

      response "200", "second write replaces the first", document: false do
        schema "$ref" => "#/components/schemas/Progress"
        before { create(:reading_progress, user: user, book: book, percentage: 0.1) }

        run_test! { expect(user.reading_progresses.sole.percentage).to eq(0.42) }
      end

      response "200", "a position read offline, older than the one of another device", document: false do
        schema "$ref" => "#/components/schemas/Progress"
        let(:payload) do
          { locator: locator, percentage: 0.42, device_name: "Pixel 8", read_at: 3.hours.ago.iso8601(3), known_at: 1.day.ago.iso8601(3),
            trail: [ { percentage: 0.41, read_at: 182.minutes.ago.iso8601(3) } ] }
        end
        before do
          book.update!(created_at: 1.month.ago)
          create(:reading_progress, user: user, book: book, percentage: 0.6, device_name: "iPad", read_at: 1.hour.ago)
        end

        run_test! do |response|
          expect(response.parsed_body).to include("percentage" => 0.6, "other" => include("device_name" => "iPad", "percentage" => 0.6))
          expect(user.reading_sessions.sole.ended_at).to be_within(5.seconds).of(3.hours.ago)
        end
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

      response "422", "invalid payload" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { locator: "text", percentage: 3 } }

        run_test! { |response| expect(response.parsed_body.dig("error", "code")).to eq("unprocessable") }
      end

      response "422", "a time that is not ISO 8601", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { locator: locator, percentage: 0.1, read_at: "yesterday" } }

        run_test! { expect(user.reading_progresses).to be_none }
      end

      response "422", "oversized locator", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { locator: { href: "a", title: "x" * 11_000 }, percentage: 0.1 } }

        run_test!
      end

      response "422", "locator field of the wrong type", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { locator: { href: "a", locations: { position: "3" } }, percentage: 0.1 } }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "message")).to include("locations.position")
          expect(user.reading_progresses).to be_none
        end
      end

      response "429", "rate limited (120 writes per minute)" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { allow(Api::V1::ProgressesController.cache_store).to receive(:increment).and_return(121) }

        run_test! { |response| expect(response.parsed_body.dig("error", "code")).to eq("rate_limited") }
      end
    end
  end

  path "/api/v1/progresses" do
    get "List the current user's progress changed since a date" do
      operationId "listProgresses"
      tags "Progress"
      description "Ordered by `updated_at, id`. Store `meta.server_time` of the first page as the next `updated_since`. " \
                  "A progress only goes away with its book, so it has no tombstone: hide it while its book is one in `listBooks`, and keep it. " \
                  "A removed book can come back, and `updated_since` does not list its progress again."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :updated_since, in: :query, schema: { type: :string, format: "date-time" }, required: false
      parameter name: :cursor, in: :query, type: :string, required: false, description: "Opaque, from meta.next_cursor"
      parameter name: :per_page, in: :query, type: :integer, required: false, description: "Default 100, clamped to 1..500"
      let(:updated_since) { nil }
      let(:cursor) { nil }
      let(:per_page) { nil }

      response "200", "progress records" do
        schema "$ref" => "#/components/schemas/ProgressList"
        before { create(:reading_progress, user: user, book: book, locator: locator, percentage: 0.42) }

        run_test! { |response| expect(response.parsed_body["data"].pluck("book_id")).to eq([ book.id ]) }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "422", "updated_since is not ISO 8601 or is in the future" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:updated_since) { "yesterday" }

        run_test!
      end
    end
  end

  describe "incremental sync" do
    let(:books) { create_list(:book, 3, status: "ready") }

    def progresses(params = {})
      get "/api/v1/progresses", params: params, headers: headers
      response.parsed_body["data"]
    end

    def ids(params = {}) = progresses(params).pluck("book_id")

    it "returns only the user's records changed after updated_since, in updated_at then id order", :aggregate_failures do
      old, recent, newest = books
      create(:reading_progress, user: user, book: newest).update_columns(updated_at: 1.hour.ago)
      create(:reading_progress, user: user, book: old).update_columns(updated_at: 3.hours.ago)
      create(:reading_progress, user: user, book: recent).update_columns(updated_at: 2.hours.ago)
      create(:reading_progress, book: books.first) # another user's

      expect(ids).to eq([ old.id, recent.id, newest.id ])
      expect(ids(updated_since: 150.minutes.ago.iso8601(3))).to eq([ recent.id, newest.id ])
      expect(ids(per_page: 2)).to eq([ old.id, recent.id ])
    end

    it "lists a record written before a sync but committed after it, then the same record again", :aggregate_failures do
      progresses
      since = response.parsed_body.dig("meta", "server_time")
      create(:reading_progress, user: user, book: book).update_columns(updated_at: 5.seconds.ago)

      listed = progresses(updated_since: since)
      expect(listed.pluck("book_id")).to eq([ book.id ])
      expect(progresses(updated_since: response.parsed_body.dig("meta", "server_time"))).to eq(listed)
    end

    # Clients hide it with the book instead of dropping it: its date stays the one of the last reading.
    it "leaves the progress of a book untouched when the book is removed, then comes back", :aggregate_failures do
      create(:reading_progress, user: user, book: book, locator: locator, percentage: 0.42).update_columns(updated_at: 1.hour.ago)
      synced = progresses
      expect(synced.sole).to include("book_id" => book.id, "percentage" => 0.42)

      book.update!(status: :missing, removed_at: Time.current)
      expect(progresses).to eq(synced)
      book.update!(status: :ready, removed_at: nil)
      expect(progresses).to eq(synced)
      expect(progresses(updated_since: 1.minute.ago.iso8601(3))).to be_empty
    end

    it "rejects a future updated_since" do
      get "/api/v1/progresses", params: { updated_since: 1.day.from_now.iso8601 }, headers: headers
      expect(response).to have_http_status(:unprocessable_content)
    end
  end
end
