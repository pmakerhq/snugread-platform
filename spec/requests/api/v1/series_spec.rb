require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/MultipleMemoizedHelpers, RSpec/ScatteredSetup, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 series", :library_roots do
  let(:user) { create(:user) }
  let(:plaintext) { ApiToken.generate(user: user, name: "spec").last }
  let(:Authorization) { "Bearer #{plaintext}" }
  let(:headers) { { "Authorization" => "Bearer #{plaintext}" } }
  let(:library) { create(:library) }
  let(:saga) { Series.create!(name: "The Saga") }
  let!(:second) { add_book("Second", series: saga, series_position: 2) }
  let!(:first) { add_book("First", series: saga, series_position: 1) }

  def add_book(title, **attributes)
    create(:book, library: library, title: title, sort_title: title.downcase, status: "ready", **attributes)
  end

  path "/api/v1/series" do
    get "List series" do
      operationId "listSeries"
      tags "Series"
      description "Series that have books, ordered by sort name."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :cursor, in: :query, type: :string, required: false, description: "Opaque, from meta.next_cursor"
      parameter name: :per_page, in: :query, type: :integer, required: false, description: "Default 100, clamped to 1..500"
      let(:cursor) { nil }
      let(:per_page) { nil }

      response "200", "a page of series" do
        schema "$ref" => "#/components/schemas/SeriesList"
        before do
          add_book("Broken", series: Series.create!(name: "Hidden"), status: "failed")
          add_book("Alone", series: Series.create!(name: "Alpha"))
          first.cover.attach(io: StringIO.new(EpubBuilder::PNG), filename: "cover.png", content_type: "image/png")
        end

        run_test! do |response|
          expect(response.parsed_body["data"].pluck("name")).to eq([ "Alpha", "The Saga" ])
          expect(response.parsed_body["data"].first).to include("books_count" => 1, "cover" => nil)
          expect(response.parsed_body["data"].last).to eq(
            "id" => saga.id, "name" => "The Saga", "sort_name" => saga.sort_name, "books_count" => 2,
            "cover" => { "full_url" => cover_api_v1_book_url(first, v: first.cover.blob_id), "medium_url" => cover_api_v1_book_url(first, size: "medium", v: first.cover.blob_id),
                         "thumb_url" => cover_api_v1_book_url(first, size: "thumb", v: first.cover.blob_id) }
          )
          expect(response.parsed_body["meta"]).to eq("next_cursor" => nil, "per_page" => 100)
        end

        it "pages with the cursor, and past the end is an empty page", :aggregate_failures do
          get "/api/v1/series", params: { per_page: 1 }, headers: headers
          expect(response.parsed_body["data"].pluck("name")).to eq([ "Alpha" ])
          get "/api/v1/series", params: { per_page: 1, cursor: response.parsed_body.dig("meta", "next_cursor") }, headers: headers
          expect(response.parsed_body["data"].pluck("name")).to eq([ "The Saga" ])
          expect(response.parsed_body.dig("meta", "next_cursor")).to be_nil
          get "/api/v1/series", params: { per_page: 1, cursor: "9" }, headers: headers
          expect(response.parsed_body).to eq("data" => [], "meta" => { "next_cursor" => nil, "per_page" => 1 })
        end
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "422", "invalid cursor" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:cursor) { "tampered" }

        run_test! { |response| expect(response.parsed_body.dig("error", "code")).to eq("invalid_cursor") }
      end
    end
  end

  path "/api/v1/series/{id}" do
    get "Show a series" do
      operationId "getSeries"
      tags "Series"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }
      let(:id) { saga.id }

      response "200", "the series" do
        schema "$ref" => "#/components/schemas/Series"

        run_test! { |response| expect(response.parsed_body).to include("id" => saga.id, "books_count" => 2, "cover" => nil) }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown, or without any book to browse" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test! do
          saga.books.update_all(status: "missing")
          get "/api/v1/series/#{saga.id}", headers: headers
          expect(response).to have_http_status(:not_found)
          expect(response.parsed_body.dig("error", "message")).to eq("Series not found")
        end
      end
    end
  end

  path "/api/v1/series/{id}/books" do
    get "List the books of a series" do
      operationId "listSeriesBooks"
      tags "Series"
      description "In volume order, unnumbered books last."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }
      let(:id) { saga.id }
      parameter name: :status, in: :query, schema: { "$ref" => "#/components/schemas/ReadStatusFilter" }, required: false
      let(:status) { nil }
      parameter name: :cursor, in: :query, type: :string, required: false, description: "Opaque, from meta.next_cursor"
      parameter name: :per_page, in: :query, type: :integer, required: false, description: "Default 100, clamped to 1..500"
      let(:cursor) { nil }
      let(:per_page) { nil }

      response "200", "a page of books" do
        schema "$ref" => "#/components/schemas/BookPage"
        before do
          add_book("Unnumbered", series: saga)
          add_book("Half", series: saga, series_position: 1.5)
          add_book("Gone", series: saga, removed_at: Time.current)
          add_book("Elsewhere")
        end

        run_test! { |response| expect(response.parsed_body["data"].pluck("title")).to eq(%w[ First Half Second Unnumbered ]) }

        it "filters by the read status of the token's user only", :aggregate_failures do
          create(:read_status, user: user, book: first, status: "read")
          create(:read_status, user: create(:user), book: second, status: "read")
          get "/api/v1/series/#{saga.id}/books", params: { status: "read" }, headers: headers
          expect(response.parsed_body["data"].pluck("id")).to eq([ first.id ])
        end
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown series" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test!
      end

      response "422", "invalid status or cursor" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:status) { "burnt" }

        run_test! do
          expect(response.parsed_body.dig("error", "details")).to eq("status" => [ "is invalid" ])
          get request.path, params: { cursor: "0" }, headers: headers
          expect(response.parsed_body.dig("error", "code")).to eq("invalid_cursor")
        end
      end
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/MultipleMemoizedHelpers, RSpec/ScatteredSetup, RSpec/VariableName
