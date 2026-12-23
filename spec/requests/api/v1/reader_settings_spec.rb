require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 reader settings" do
  let(:user) { create(:user) }
  let(:plaintext) { ApiToken.generate(user: user, name: "spec").last }
  let(:Authorization) { "Bearer #{plaintext}" }

  path "/api/v1/reader_settings" do
    get "Read the current user's reader settings" do
      operationId "getReaderSettings"
      tags "Reader settings"
      produces "application/json"
      security [ { bearer: [] } ]

      response "200", "the settings, with defaults for the ones never changed" do
        schema "$ref" => "#/components/schemas/ReaderSettings"
        before { user.update!(theme: "sepia") }

        run_test! do |response|
          expect(response.parsed_body).to eq("font" => "publisher", "font_size" => 100, "theme" => "sepia", "margins" => "normal")
        end
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end
    end

    patch "Update the current user's reader settings" do
      operationId "updateReaderSettings"
      tags "Reader settings"
      description "Shared with the web reader. Omitted or null fields keep their current value."
      consumes "application/json"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/ReaderSettingsUpdate" }
      let(:payload) { { font: "serif", font_size: 140, theme: "dark", margins: "wide" } }

      response "200", "the updated settings" do
        schema "$ref" => "#/components/schemas/ReaderSettings"

        run_test! do |response|
          expect(response.parsed_body).to eq("font" => "serif", "font_size" => 140, "theme" => "dark", "margins" => "wide")
          expect(user.reload.reader_settings_with_defaults).to eq(response.parsed_body)
        end
      end

      response "200", "omitted, null and unknown fields change nothing", document: false do
        schema "$ref" => "#/components/schemas/ReaderSettings"
        let(:payload) { { theme: "dark", font: nil, role: "admin" } }
        before { user.update!(font: "serif", margins: "wide") }

        run_test! do |response|
          expect(response.parsed_body).to eq("font" => "serif", "font_size" => 100, "theme" => "dark", "margins" => "wide")
          expect(user.reload).to be_member
        end
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "422", "invalid value" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { theme: "neon", font_size: 999 } }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "details").keys).to contain_exactly("theme", "font_size")
          expect(user.reload.reader_settings).to eq({})
        end
      end
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/VariableName
