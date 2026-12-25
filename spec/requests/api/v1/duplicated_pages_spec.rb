require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/MultipleMemoizedHelpers, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 duplicated pages", :library_roots do
  include_context "with an API token"

  let(:user) { create(:user) }
  let(:series) { Series.create!(name: "Cycle") }
  let(:library) { create(:library) }
  let!(:volumes) do
    [ 2, 1, 3 ].map { |i| create(:book, library:, relative_path: "v#{i}.cbz", format: "cbz", status: "ready", series:, series_position: i, title: ("Volume #{i}" unless i == 3)) }
  end

  before { volumes.each { it.comic_pages.create!(position: 1, entry_name: "1.png", sha256: "a" * 64, dhash: "ab" * 8) } }

  path "/api/v1/books/{id}/duplicated_pages" do
    get "List the duplicated pages of a comic" do
      operationId "getBookDuplicatedPages"
      tags "Books"
      description "Pages that are several times in the archive, or shared with other volumes of the series at one of its ends. For information: nothing removes them. " \
                  "CBZ and CBR only, empty for another book and until the pages were compared, in the background after the import."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }
      let(:id) { volumes.first.id }

      response "200", "the duplicated pages" do
        schema "$ref" => "#/components/schemas/DuplicatedPageList"

        run_test! { |response| expect(response.parsed_body).to eq("data" => [ { "page" => 1, "repeated" => false, "volumes" => 3 } ]) }
      end

      response "200", "none", document: false do
        schema "$ref" => "#/components/schemas/DuplicatedPageList"
        let(:id) { create(:book, format: "epub", status: "ready").id }

        run_test! { |response| expect(response.parsed_body).to eq("data" => []) }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown or removed book" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { volumes.first.update_columns(removed_at: Time.current) }

        run_test!
      end
    end
  end

  path "/api/v1/series/{id}/duplicated_pages" do
    get "List the duplicated pages of the comics of a series" do
      operationId "getSeriesDuplicatedPages"
      tags "Series"
      description "`getBookDuplicatedPages` for every volume at once."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }
      let(:id) { series.id }

      response "200", "the volumes with duplicated pages" do
        schema "$ref" => "#/components/schemas/SeriesDuplicatedPages"

        run_test! do |response|
          expect(response.parsed_body["data"].map { it.values_at("book_id", "title") }).to eq([ [ volumes[1].id, "Volume 1" ], [ volumes[0].id, "Volume 2" ], [ volumes[2].id, "v3" ] ])
          expect(response.parsed_body["data"].pluck("pages")).to all(eq([ { "page" => 1, "repeated" => false, "volumes" => 3 } ]))
        end
      end

      response "200", "without the volumes that have none", document: false do
        schema "$ref" => "#/components/schemas/SeriesDuplicatedPages"
        before { volumes.first.comic_pages.delete_all }

        run_test! { |response| expect(response.parsed_body).to eq("data" => []) }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown series, or a series without books" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test!
      end
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/MultipleMemoizedHelpers, RSpec/VariableName
