require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/MultipleMemoizedHelpers, RSpec/ScatteredSetup, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 shelves", :library_roots do
  let(:user) { create(:user) }
  let(:plaintext) { ApiToken.generate(user: user, name: "spec").last }
  let(:Authorization) { "Bearer #{plaintext}" }
  let(:headers) { { "Authorization" => "Bearer #{plaintext}" } }

  path "/api/v1/shelves" do
    get "List smart shelves" do
      operationId "listShelves"
      tags "Shelves"
      description "Built-in views computed by the server. Not paginated."
      produces "application/json"
      security [ { bearer: [] } ]

      response "200", "the shelves" do
        schema "$ref" => "#/components/schemas/ShelfList"

        run_test! do |response|
          expect(response.parsed_body["data"].pluck("id")).to eq(SmartShelf.all.map(&:key))
          expect(response.parsed_body["data"].first["name"]).to eq(I18n.t("shelves.no_cover.name"))
        end

        it "counts their books and series", :aggregate_failures do
          saga = Series.for_name("Saga")
          [ 1, 3 ].each { create(:book, status: "ready", series: saga, series_position: _1, created_at: 60.days.ago) }
          create(:book, status: "ready")
          create(:book, status: "failed")
          get "/api/v1/shelves", headers: headers
          counts = response.parsed_body["data"].to_h { [ _1["id"], _1.values_at("books_count", "series_count") ] }
          expect(counts).to eq("no_cover" => [ 3, 1 ], "incomplete_series" => [ 2, 1 ], "recently_added" => [ 1, 0 ])
        end

        it "names them in the user's language" do
          user.update!(locale: "fr")
          get "/api/v1/shelves", headers: headers
          expect(response.parsed_body["data"].first["name"]).to eq(I18n.t("shelves.no_cover.name", locale: :fr))
        end
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end
    end
  end

  path "/api/v1/shelves/{id}/books" do
    get "List the books of a shelf" do
      operationId "listShelfBooks"
      tags "Shelves"
      description "In the order of the shelf."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :string }, description: "Shelf id, from listShelves"
      let(:id) { "recently_added" }
      parameter name: :cursor, in: :query, type: :string, required: false, description: "Opaque, from meta.next_cursor"
      parameter name: :per_page, in: :query, type: :integer, required: false, description: "Default 100, clamped to 1..500"
      let(:cursor) { nil }
      let(:per_page) { nil }

      response "200", "a page of books" do
        schema "$ref" => "#/components/schemas/BookPage"
        before do
          create(:book, title: "Old", status: "ready", created_at: 60.days.ago)
          create(:book, title: "New", status: "ready", created_at: 2.days.ago)
          create(:book, title: "Newest", status: "ready", created_at: 1.day.ago)
        end

        run_test! { |response| expect(response.parsed_body["data"].pluck("title")).to eq(%w[ Newest New ]) }

        it "serves the same books as every shelf" do
          SmartShelf.all.each do |shelf|
            get "/api/v1/shelves/#{shelf.key}/books", headers: headers
            expect(response.parsed_body["data"].pluck("id")).to eq(shelf.relation.map(&:id))
          end
        end
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown shelf" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { "nope" }

        run_test!
      end

      response "422", "invalid cursor" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:cursor) { "tampered" }

        run_test! { |response| expect(response.parsed_body.dig("error", "code")).to eq("invalid_cursor") }
      end
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/MultipleMemoizedHelpers, RSpec/ScatteredSetup, RSpec/VariableName
