require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/MultipleMemoizedHelpers, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 highlight search and export" do
  let(:user) { create(:user) }
  let(:plaintext) { ApiToken.generate(user: user, name: "spec").last }
  let(:Authorization) { "Bearer #{plaintext}" }
  let(:headers) { { "Authorization" => "Bearer #{plaintext}" } }
  let(:book) { create(:book, title: "Emma", status: "ready") }
  let(:q) { nil }
  let(:book_id) { nil }
  let!(:forest) { create(:annotation, user: user, book: book, text: "la forêt profonde", note: "À relire") }
  let!(:elsewhere) { create(:annotation, user: user, text: "la forêt claire", created_at: 1.day.ago) }

  before { create(:annotation, book: book, text: "la forêt d'un autre") }

  path "/api/v1/highlights/search" do
    get "Search the highlights and notes of the current user" do
      operationId "searchHighlights"
      tags "Highlights"
      description "Every highlight without `q`. By book, the last highlighted first, then in reading order. To keep a copy on the device, " \
                  "sync `/api/v1/highlights` instead. Highlights of a removed book are listed until it is deleted for good."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :q, in: :query, type: :string, required: false, description: "Words of the text or the note, whatever the accents and the order; the last one can be unfinished"
      parameter name: :book_id, in: :query, schema: { type: :integer, format: :int64 }, required: false
      parameter name: :cursor, in: :query, type: :string, required: false, description: "Opaque, from meta.next_cursor"
      parameter name: :per_page, in: :query, type: :integer, required: false, description: "Default 100, clamped to 1..500"
      let(:cursor) { nil }
      let(:per_page) { nil }

      response "200", "highlights" do
        schema "$ref" => "#/components/schemas/HighlightPage"
        let(:q) { "relire foret" }

        run_test! { |response| expect(response.parsed_body["data"].pluck("id")).to eq([ forest.id ]) }

        it "pages through all of them, never those of another user" do
          get "/api/v1/highlights/search", params: { per_page: 1 }, headers: headers
          expect(response.parsed_body["data"].pluck("id")).to eq([ forest.id ])
          get "/api/v1/highlights/search", params: { per_page: 1, cursor: response.parsed_body.dig("meta", "next_cursor") }, headers: headers
          expect(response.parsed_body["data"].pluck("id")).to eq([ elsewhere.id ])
          expect(response.parsed_body.dig("meta", "next_cursor")).to be_nil
        end

        it "filters by book" do
          get "/api/v1/highlights/search", params: { book_id: elsewhere.book_id }, headers: headers
          expect(response.parsed_body["data"].pluck("id")).to eq([ elsewhere.id ])
        end
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "422", "invalid cursor" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:cursor) { "nope" }

        run_test!
      end
    end
  end

  path "/api/v1/highlights/export" do
    get "Export highlights and notes as Markdown" do
      operationId "exportHighlights"
      tags "Highlights"
      description "All of them, or those found by `q` and `book_id` as in the search, by book title and in reading order."
      # Errors are JSON; the Markdown is set as raw content, since rswag validates a response `schema` by parsing the body as JSON.
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :q, in: :query, type: :string, required: false
      parameter name: :book_id, in: :query, schema: { type: :integer, format: :int64 }, required: false

      response "200", "the Markdown file" do
        metadata[:response][:content] = { "text/markdown" => { schema: { type: :string, format: :binary } } }

        run_test! do |response|
          expect(response.media_type).to eq("text/markdown")
          expect(response.headers["Content-Disposition"]).to include("snugread-highlights.md")
          expect(response.body).to include("# Emma", "> la forêt profonde", "> la forêt claire")
          expect(response.body).not_to include("autre")
        end

        it "is the file of the web export" do
          get "/api/v1/highlights/export", params: { book_id: book.id }, headers: headers
          exported = response.body
          sign_in_as(user)
          get highlights_path(format: :md, book_id: book.id)
          expect(response.body).to eq(exported)
        end
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/MultipleMemoizedHelpers, RSpec/VariableName
