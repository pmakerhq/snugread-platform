require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/MultipleMemoizedHelpers, RSpec/ScatteredSetup, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 saved filters", :library_roots do
  let(:user) { create(:user) }
  let(:plaintext) { ApiToken.generate(user: user, name: "spec").last }
  let(:Authorization) { "Bearer #{plaintext}" }
  let(:headers) { { "Authorization" => "Bearer #{plaintext}" } }
  let!(:saved_filter) { create(:saved_filter, user: user, name: "French comics", params: { "language" => "fr", "formats" => %w[ cbz ] }) }

  path "/api/v1/saved_filters" do
    get "List saved filters" do
      operationId "listSavedFilters"
      tags "Saved filters"
      description "The current user's, ordered by name."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :cursor, in: :query, type: :string, required: false, description: "Opaque, from meta.next_cursor"
      parameter name: :per_page, in: :query, type: :integer, required: false, description: "Default 100, clamped to 1..500"
      let(:cursor) { nil }
      let(:per_page) { nil }

      response "200", "a page of saved filters" do
        schema "$ref" => "#/components/schemas/SavedFilterList"
        before do
          create(:saved_filter, name: "Somebody else's")
          create(:saved_filter, user: user, name: "a first one", params: { "author_id" => 0 })
        end

        run_test! do |response|
          expect(response.parsed_body["data"].pluck("name", "stale")).to eq([ [ "a first one", true ], [ "French comics", false ] ])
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

    post "Save a filter" do
      operationId "createSavedFilter"
      tags "Saved filters"
      consumes "application/json"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/SavedFilterCreate" }
      let(:payload) { { name: " Short unread ", filter: { library_ids: [ 3 ], length: "short", status: "none", has_cover: false, author_id: nil, formats: nil, sort: "added" } } }

      response "201", "the saved filter" do
        schema "$ref" => "#/components/schemas/SavedFilter"

        run_test! do |response|
          expect(response.parsed_body).to include("name" => "Short unread", "stale" => true)
          expect(response.parsed_body["filter"]).to include("library_ids" => [ 3 ], "length" => "short", "has_cover" => false, "sort" => "added", "direction" => "desc")
          expect(user.saved_filters.find(response.parsed_body["id"]).params).to eq(
            "library_ids" => [ 3 ], "length" => "short", "status" => "none", "has_cover" => "0", "sort" => "added"
          )
        end
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "422", "name missing, too long or taken, or invalid criterion" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { name: "french COMICS", filter: {} } }

        run_test! do
          expect(response.parsed_body.dig("error", "details").keys).to eq([ "name" ])
          [ [ {}, "name" ], [ { name: "New", filter: { status: "burnt" } }, "status" ], [ { name: "New", filter: "fr" }, "filter" ] ].each do |body, key|
            post "/api/v1/saved_filters", params: body, headers: headers, as: :json
            expect(response).to have_http_status(:unprocessable_content)
            expect(response.parsed_body.dig("error", "details").keys).to eq([ key ])
          end
          expect(user.saved_filters.count).to eq(1)
        end
      end
    end
  end

  path "/api/v1/saved_filters/{id}" do
    get "Show a saved filter" do
      operationId "getSavedFilter"
      tags "Saved filters"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }
      let(:id) { saved_filter.id }

      response "200", "the saved filter" do
        schema "$ref" => "#/components/schemas/SavedFilter"

        run_test! do |response|
          expect(response.parsed_body).to include(
            "id" => saved_filter.id, "name" => "French comics", "stale" => false,
            "filter" => { "library_ids" => [], "author_id" => nil, "series_id" => nil, "language" => "fr", "formats" => [ "cbz" ], "length" => nil,
                          "status" => nil, "has_cover" => nil, "added_since" => nil, "added_until" => nil, "tag_id" => nil,
                       "published_from" => nil, "published_to" => nil, "sort" => "title", "direction" => "asc" }
          )
        end
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown, or another user's" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { create(:saved_filter, name: "Theirs").id }

        run_test! { expect(SavedFilter.find(id).name).to eq("Theirs") }
      end
    end

    patch "Rename a saved filter" do
      operationId "updateSavedFilter"
      tags "Saved filters"
      consumes "application/json"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }
      let(:id) { saved_filter.id }
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/SavedFilterUpdate" }
      let(:payload) { { name: "Renamed" } }

      response "200", "the renamed filter" do
        schema "$ref" => "#/components/schemas/SavedFilter"

        run_test! { |response| expect(response.parsed_body).to include("name" => "Renamed", "filter" => include("language" => "fr")) }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown, or another user's" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { create(:saved_filter, name: "Theirs").id }

        run_test! { expect(SavedFilter.find(id).name).to eq("Theirs") }
      end

      response "422", "name missing, too long or taken" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { name: " " } }

        run_test! { expect(saved_filter.reload.name).to eq("French comics") }
      end
    end

    delete "Delete a saved filter" do
      operationId "deleteSavedFilter"
      tags "Saved filters"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }
      let(:id) { saved_filter.id }

      response "204", "deleted" do
        run_test! { expect(SavedFilter.exists?(saved_filter.id)).to be false }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown, or another user's" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { create(:saved_filter, name: "Theirs").id }

        run_test! { expect(SavedFilter.find(id).name).to eq("Theirs") }
      end
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/MultipleMemoizedHelpers, RSpec/ScatteredSetup, RSpec/VariableName
