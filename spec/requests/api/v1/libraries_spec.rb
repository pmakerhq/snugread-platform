require "swagger_helper"
# rubocop:disable RSpec/MultipleMemoizedHelpers, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 libraries", :library_roots do
  let(:plaintext) { ApiToken.generate(user: create(:user), name: "spec").last }
  let(:Authorization) { "Bearer #{plaintext}" }

  path "/api/v1/libraries" do
    get "List libraries" do
      operationId "listLibraries"
      tags "Libraries"
      description "Ordered by name."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :cursor, in: :query, type: :string, required: false, description: "Opaque, from meta.next_cursor"
      parameter name: :per_page, in: :query, type: :integer, required: false, description: "Default 100, clamped to 1..500"
      let(:cursor) { nil }
      let(:per_page) { nil }

      response "200", "a page of libraries" do
        schema "$ref" => "#/components/schemas/LibraryList"
        let!(:novels) { create(:library, name: "Novels") }
        let!(:comics) { create(:library, name: "Comics") }

        run_test! do |response|
          expect(response.parsed_body).to eq(
            "data" => [ { "id" => comics.id, "name" => "Comics", "slug" => "comics", "kind" => "managed" },
                        { "id" => novels.id, "name" => "Novels", "slug" => "novels", "kind" => "managed" } ],
            "meta" => { "next_cursor" => nil, "per_page" => 100 }
          )
        end

        it "pages with the cursor" do
          headers = { "Authorization" => "Bearer #{plaintext}" }
          get "/api/v1/libraries", params: { per_page: 1 }, headers: headers
          expect(response.parsed_body["data"].pluck("name")).to eq([ "Comics" ])
          get "/api/v1/libraries", params: { per_page: 1, cursor: response.parsed_body.dig("meta", "next_cursor") }, headers: headers
          expect(response.parsed_body["data"].pluck("name")).to eq([ "Novels" ])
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
end
# rubocop:enable RSpec/MultipleMemoizedHelpers, RSpec/VariableName
