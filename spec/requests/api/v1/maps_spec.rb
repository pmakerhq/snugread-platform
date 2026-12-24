require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 library map" do
  let(:user) { create(:user) }
  let(:Authorization) { "Bearer #{ApiToken.generate(user: user, name: "spec").last}" }

  path "/api/v1/map" do
    get "The library as neighbourhoods of close books" do
      operationId "getLibraryMap"
      tags "Library map"
      description "Books about the same things are in the same area, and areas with something in common are next to each other. Areas keep their place while the library stays about the same."
      produces "application/json"
      security [ { bearer: [] } ]

      response "200", "the map" do
        schema "$ref" => "#/components/schemas/LibraryMap"
        before do
          drawn_library
          user.read_statuses.create!(book: area("Whaling").typical.first, status: "read")
          create(:user).read_statuses.create!(book: area("Gardening").typical.first, status: "read")
        end

        run_test! do |response|
          areas = response.parsed_body["data"]
          expect(areas.to_h { [ it["name"], it["read_count"] ] }).to eq("Whaling" => 1, "Detective stories" => 0, "Love stories" => 0, "Gardening" => 0)
          expect(areas).to all(include("books_count" => 8, "row" => 0, "book_ids" => have_attributes(size: 4), "close_to" => have_attributes(size: 3)))
          expect(areas.pluck("column")).to eq([ 0, 1, 2, 3 ])
        end
      end

      response "404", "no map: no embedding model, or too few books" do
        schema "$ref" => "#/components/schemas/ApiError"
        before do
          drawn_library
          Setting.instance.update!(reading_assistant: false)
        end

        run_test!
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end
    end
  end

  path "/api/v1/map/areas/{id}/books" do
    get "Books of an area" do
      operationId "listLibraryMapAreaBooks"
      tags "Library map"
      description "The most typical of the area first."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }
      parameter name: :cursor, in: :query, type: :string, required: false, description: "Opaque, from meta.next_cursor"
      parameter name: :per_page, in: :query, type: :integer, required: false, description: "Default 100, clamped to 1..500"
      let(:cursor) { nil }
      let(:per_page) { 5 }
      let(:id) { area("Whaling").id }

      before { drawn_library }

      response "200", "a page of books" do
        schema "$ref" => "#/components/schemas/BookPage"

        run_test! do |response|
          expect(response.parsed_body["data"].pluck("title")).to all(start_with("A whale")).and have_attributes(size: 5)
        end
      end

      response "404", "unknown area" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test!
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/VariableName
