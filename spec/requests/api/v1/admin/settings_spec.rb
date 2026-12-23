require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/VariableName, RSpec/MultipleMemoizedHelpers -- rswag response groups each need their own setup

RSpec.describe "API v1 admin settings" do
  include_context "with an API token"

  path "/api/v1/admin/settings" do
    get "Read the server settings" do
      operationId "getSettings"
      tags "Administration: settings"
      description "Keys and internal addresses are never returned."
      produces "application/json"
      security [ { bearer: [] } ]

      response "200", "the settings" do
        schema "$ref" => "#/components/schemas/AdminSettings"
        before { use_ai_backend(:claude) }

        run_test! do |response|
          expect(response.parsed_body).to eq("ai_identification" => true, "write_corrections" => true, "ai_backend" => "claude", "public_url" => nil)
          expect(response.body).not_to include("sk-test")
        end
      end

      response "200", "the address of the AI server stays private", document: false do
        schema "$ref" => "#/components/schemas/AdminSettings"
        before { use_ai_backend(:ollama, enabled: false) }

        run_test! do |response|
          expect(response.parsed_body).to include("ai_identification" => false, "ai_backend" => "ollama")
          expect(response.body).not_to include("ollama.example.com")
        end
      end

      include_context "with refusals of non-admins"
    end

    patch "Update the server settings" do
      operationId "updateSettings"
      tags "Administration: settings"
      consumes "application/json"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/AdminSettingsUpdate" }
      let(:payload) { { ai_identification: nil, write_corrections: false } }

      response "200", "the updated settings" do
        schema "$ref" => "#/components/schemas/AdminSettings"
        before { use_ai_backend(:ollama) }

        run_test! do |response|
          expect(response.parsed_body).to include("ai_identification" => true, "write_corrections" => false)
          expect(Setting.instance).to have_attributes(ai_identification: true, write_corrections: false)
        end
      end

      include_context "with refusals of non-admins"

      response "422", "AI identification without a configured backend" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { ai_identification: true } }
        before { use_ai_backend(nil) }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "details").keys).to eq([ "ai_identification" ])
          expect(Setting.instance).not_to be_ai_identification
        end
      end
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/VariableName, RSpec/MultipleMemoizedHelpers
