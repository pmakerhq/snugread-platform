require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/MultipleMemoizedHelpers, RSpec/ScatteredSetup, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 comic settings", :library_roots do
  let(:user) { create(:user) }
  let(:plaintext) { ApiToken.generate(user: user, name: "spec").last }
  let(:Authorization) { "Bearer #{plaintext}" }
  let(:book) { comic("saga1.cbz") }
  let(:book_id) { book.id }

  # A volume of the same series, whose file says it reads from right to left.
  def comic(name)
    library = Library.first || create(:library)
    series = Series.find_or_create_by!(name: "Saga")
    build_cbz(Pathname(library.path).join(name), info: comic_info("<Manga>YesAndRightToLeft</Manga>"))
    create(:book, library:, series:, relative_path: name, format: "cbz", status: "ready", checksum: SecureRandom.hex(32))
  end

  path "/api/v1/books/{book_id}/comic_settings" do
    parameter name: :book_id, in: :path, schema: { type: :integer, format: :int64 }

    get "Read how the current user reads this comic" do
      operationId "getComicSettings"
      tags "Reader settings"
      description "CBZ and CBR books only. `direction` and `layout` are shared by every volume of the series. The direction is " \
                  "the user's choice, else the one the file states (ComicInfo `Manga`), else `ltr`."
      produces "application/json"
      security [ { bearer: [] } ]

      response "200", "the settings, with defaults for the ones never chosen" do
        schema "$ref" => "#/components/schemas/ComicSettings"

        run_test! do |response|
          expect(response.parsed_body).to eq("direction" => "rtl", "layout" => "single", "standalone_pages" => [])
        end
      end

      response "200", "what was chosen for another volume of the series", document: false do
        schema "$ref" => "#/components/schemas/ComicSettings"
        before { ComicSetting.save_for!(user:, book: comic("saga2.cbz"), direction: "ltr", layout: "double", standalone_pages: [ 4 ]) }

        run_test! do |response|
          expect(response.parsed_body).to eq("direction" => "ltr", "layout" => "double", "standalone_pages" => [])
        end
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown book, or not a comic" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:book_id) { create(:book, format: "epub", status: "ready").id }

        run_test!
      end
    end

    patch "Update how the current user reads this comic" do
      operationId "updateComicSettings"
      tags "Reader settings"
      description "Shared with the web reader. Omitted or null fields keep their current value. `direction` and `layout` apply to " \
                  "the whole series; `standalone_pages` replaces the list of this book, an empty list puts every page back in pairs."
      consumes "application/json"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/ComicSettingsUpdate" }
      let(:payload) { { layout: "double", standalone_pages: [ 2 ] } }

      response "200", "the updated settings" do
        schema "$ref" => "#/components/schemas/ComicSettings"

        run_test! do |response|
          expect(response.parsed_body).to eq("direction" => "rtl", "layout" => "double", "standalone_pages" => [ 2 ])
          expect(ComicSetting.pluck(:user_id).uniq).to eq([ user.id ])
        end
      end

      response "200", "null and unknown fields change nothing", document: false do
        schema "$ref" => "#/components/schemas/ComicSettings"
        let(:payload) { { direction: nil, layout: nil, standalone_pages: nil, user_id: 1 } }
        before { ComicSetting.save_for!(user:, book:, layout: "scroll") }

        run_test! do |response|
          expect(response.parsed_body).to include("direction" => "rtl", "layout" => "scroll")
        end
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown book, or not a comic" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:book_id) { 0 }

        run_test!
      end

      response "422", "invalid value" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { direction: "up", layout: "triple" } }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "details").keys).to contain_exactly("direction", "layout")
        end
      end
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/MultipleMemoizedHelpers, RSpec/ScatteredSetup, RSpec/VariableName
