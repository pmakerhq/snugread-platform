require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/MultipleMemoizedHelpers, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 highlights" do
  let(:user) { create(:user) }
  let(:plaintext) { ApiToken.generate(user: user, name: "spec").last }
  let(:Authorization) { "Bearer #{plaintext}" }
  let(:headers) { { "Authorization" => "Bearer #{plaintext}" } }
  let(:book) { create(:book, status: "ready") }
  # What a native reader sends: no CFI.
  let(:locator) do
    { "href" => "OEBPS/ch1.xhtml", "type" => "application/xhtml+xml", "locations" => { "progression" => 0.4, "totalProgression" => 0.2 },
      "text" => { "before" => "The wind rose and ", "highlight" => "the sea", "after" => " began to roar" } }
  end

  path "/api/v1/highlights" do
    get "List the current user's highlights changed since a date" do
      operationId "listHighlights"
      tags "Highlights"
      description "Ordered by `updated_at, id`. Store `meta.server_time` of the first page as the next `updated_since`. " \
                  "With `updated_since`, deleted highlights are listed too, as tombstones."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :updated_since, in: :query, schema: { type: :string, format: "date-time" }, required: false
      parameter name: :cursor, in: :query, type: :string, required: false, description: "Opaque, from meta.next_cursor"
      parameter name: :per_page, in: :query, type: :integer, required: false, description: "Default 100, clamped to 1..500"
      let(:updated_since) { nil }
      let(:cursor) { nil }
      let(:per_page) { nil }

      response "200", "highlights" do
        schema "$ref" => "#/components/schemas/HighlightList"
        let(:updated_since) { 1.minute.ago.iso8601 }
        before do
          create(:annotation, user: user, book: book)
          create(:annotation, user: user, book: book).destroy!
        end

        run_test! do |response|
          expect(response.parsed_body["data"].first).to include("book_id" => book.id, "uuid" => nil, "locator" => include("text"))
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

    post "Create a highlight" do
      operationId "createHighlight"
      tags "Highlights"
      description "EPUB, MOBI and AZW3 books only. Send a `uuid` to retry safely after a lost response: the second request returns the first highlight."
      consumes "application/json"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/HighlightCreate" }
      let(:uuid) { SecureRandom.uuid }
      let(:payload) { { uuid: uuid, book_id: book.id, text: "the sea", color: "blue", note: "nice", locator: locator } }

      response "201", "created" do
        schema "$ref" => "#/components/schemas/Highlight"

        run_test! do |response|
          expect(response.parsed_body).to include("uuid" => uuid, "book_id" => book.id, "text" => "the sea", "color" => "blue", "note" => "nice", "locator" => locator)
          expect(user.annotations.sole).to have_attributes(id: response.parsed_body["id"], uuid: uuid)
        end
      end

      response "201", "optional fields left out or null", document: false do
        schema "$ref" => "#/components/schemas/Highlight"
        let(:payload) { { book_id: book.id, text: "the sea", locator: locator, uuid: nil, color: nil } }

        run_test! { |response| expect(response.parsed_body).to include("uuid" => nil, "color" => "yellow", "note" => nil) }
      end

      response "200", "already created with this uuid: the existing highlight, unchanged" do
        schema "$ref" => "#/components/schemas/Highlight"
        let!(:existing) { create(:annotation, user: user, book: book, uuid: uuid) }
        let(:payload) { super().merge(uuid: uuid.upcase) }

        run_test! do |response|
          expect(response.parsed_body).to include("id" => existing.id, "color" => "yellow")
          expect(user.annotations.count).to eq(1)
        end
      end

      response "201", "made offline two days ago", document: false do
        schema "$ref" => "#/components/schemas/Highlight"
        let(:payload) { super().merge(created_at: 2.days.ago.iso8601) }
        before { book.update!(created_at: 1.month.ago) }

        run_test! { expect(user.annotations.sole).to have_attributes(created_at: be_within(5.seconds).of(2.days.ago), updated_at: be_within(1.minute).of(Time.current)) }
      end

      response "201", "a uuid another user has is free", document: false do
        schema "$ref" => "#/components/schemas/Highlight"
        before { create(:annotation, book: book, uuid: uuid) }

        run_test! { expect(user.annotations.sole.uuid).to eq(uuid) }
      end

      response "400", "book_id is missing" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { super().except(:book_id) }

        run_test!
      end

      response "422", "invalid color, text, note or uuid, book without highlights (PDF, comics), or locator without a place in the book" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { super().merge(locator: { href: "ch1.xhtml" }) }

        run_test! { |response| expect(response.parsed_body.dig("error", "details").keys).to eq([ "locator" ]) }
      end

      response "422", "unknown color", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { super().merge(color: "red") }

        run_test! { |response| expect(response.parsed_body.dig("error", "details").keys).to eq([ "color" ]) }
      end

      response "422", "malformed uuid", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { super().merge(uuid: "42") }

        run_test! { |response| expect(response.parsed_body.dig("error", "details").keys).to eq([ "uuid" ]) }
      end

      response "422", "blank text", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { super().merge(text: " ") }

        run_test! { |response| expect(response.parsed_body.dig("error", "details").keys).to eq([ "text" ]) }
      end

      response "422", "a PDF", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:book) { create(:book, format: "pdf", status: "ready") }

        run_test! { |response| expect(response.parsed_body.dig("error", "details").keys).to eq([ "book" ]) }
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
        before { allow(Api::V1::HighlightsController.cache_store).to receive(:increment).and_return(121) }

        run_test! { |response| expect(response.parsed_body.dig("error", "code")).to eq("rate_limited") }
      end
    end
  end

  path "/api/v1/highlights/{id}" do
    parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }
    let(:highlight) { create(:annotation, user: user, book: book) }
    let(:id) { highlight.id }

    patch "Change the color or the note of a highlight" do
      operationId "updateHighlight"
      tags "Highlights"
      description "An omitted or null field keeps its current value."
      consumes "application/json"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/HighlightUpdate" }
      let(:payload) { { color: "pink", note: "why" } }

      response "200", "the updated highlight" do
        schema "$ref" => "#/components/schemas/Highlight"

        run_test! do |response|
          expect(response.parsed_body).to include("color" => "pink", "note" => "why", "text" => "the sea began to roar")
          expect(highlight.reload).to have_attributes(color: "pink", note: "why")
        end
      end

      response "200", "null keeps the value, an empty note removes it, the rest cannot change", document: false do
        schema "$ref" => "#/components/schemas/Highlight"
        let(:highlight) { create(:annotation, user: user, book: book, note: "old", color: "green") }
        let(:payload) { { color: nil, note: "", text: "tampered" } }

        run_test! { |response| expect(response.parsed_body).to include("color" => "green", "note" => nil, "text" => "the sea began to roar") }
      end

      response "422", "invalid color or note" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { super().merge(color: "red") }

        run_test! { |response| expect(response.parsed_body.dig("error", "details").keys).to eq([ "color" ]) }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown highlight" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test!
      end

      response "404", "another user's highlight", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:highlight) { create(:annotation, book: book) }

        run_test!
      end
    end

    delete "Delete a highlight" do
      operationId "deleteHighlight"
      tags "Highlights"
      description "The deletion then appears in the list. After a lost response, a 404 means it is already deleted."
      produces "application/json"
      security [ { bearer: [] } ]

      response "204", "deleted" do
        run_test! { expect(user.annotations.count).to eq(0) }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown highlight" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test!
      end

      response "404", "another user's highlight", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:highlight) { create(:annotation, book: book) }

        run_test! { expect(highlight.reload).to be_present }
      end
    end
  end

  describe "incremental sync" do
    it_behaves_like "an incremental sync list" do
      let(:token_user) { user }
      let(:list_path) { "/api/v1/highlights" }
      let(:key) { "id" }
      let(:create_record) { ->(owner) { create(:annotation, user: owner) } }
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/MultipleMemoizedHelpers, RSpec/VariableName
