require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/VariableName, RSpec/MultipleMemoizedHelpers -- rswag response groups each need their own setup

RSpec.describe "API v1 tokens" do
  include_context "with an API token"

  let(:user) { create(:user) }

  path "/api/v1/api_tokens" do
    get "List the current user's API tokens" do
      operationId "listApiTokens"
      tags "Account"
      description "Newest first, revoked ones included. The token itself is never returned."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :cursor, in: :query, type: :string, required: false, description: "Opaque, from meta.next_cursor"
      parameter name: :per_page, in: :query, type: :integer, required: false, description: "Default 100, clamped to 1..500"
      let(:cursor) { nil }
      let(:per_page) { nil }

      response "200", "a page of tokens" do
        schema "$ref" => "#/components/schemas/ApiTokenList"
        before do
          create(:api_token, name: "Someone else's")
          create(:api_token, user: user, name: "Old phone", created_at: 1.day.ago, revoked_at: Time.current)
        end

        run_test! do |response|
          expect(response.parsed_body["data"].map { _1.values_at("name", "current") }).to eq([ [ "spec", true ], [ "Old phone", false ] ])
          expect(response.parsed_body["data"].pluck("revoked_at")).to match([ nil, be_present ])
          expect(response.body).not_to include(token_and_plaintext.first.token_digest)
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

        run_test!
      end
    end

    post "Create an API token for the current user" do
      operationId "createApiToken"
      tags "Account"
      description "For another device or a script: it gives the same rights as the account. The password is asked again, so that a stolen token cannot make others that would outlive it. " \
                  "Attempts share the limit of password sign-ins: 10 in 3 minutes for each address. A user who never chose a password creates tokens on the web."
      consumes "application/json"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/ApiTokenCreate" }
      let(:password) { "correct horse battery" }
      let(:user) { create(:user, password:) }
      let(:payload) { { name: "Backup script", password: } }

      response "201", "the token, readable this time only" do
        schema "$ref" => "#/components/schemas/CreatedApiToken"

        run_test! do |response|
          created = ApiToken.authenticate(response.parsed_body["token"])
          expect(created).to have_attributes(user:, name: "Backup script")
          expect(response.parsed_body).to include("id" => created.id, "name" => "Backup script", "current" => false, "last_used_at" => nil, "revoked_at" => nil)
          expect(response.headers["Cache-Control"]).to eq("no-store")
        end
      end

      response "400", "missing name or password" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { name: "Backup script" } }

        run_test! { expect(user.api_tokens.count).to eq(1) }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test! { expect(ApiToken.count).to eq(0) }
      end

      response "422", "wrong password (`details.password`), or invalid name" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { name: "Backup script", password: "wrong" } }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "details").keys).to eq([ "password" ])
          expect(user.api_tokens.count).to eq(1)
        end
      end

      response "422", "a name that is too long", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { name: "a" * 101, password: } }

        run_test! { |response| expect(response.parsed_body.dig("error", "details").keys).to eq([ "name" ]) }
      end

      response "429", "too many attempts, sign-ins included" do
        schema "$ref" => "#/components/schemas/ApiError"
        before do
          token_and_plaintext
          10.times { post "/api/v1/session", params: { email_address: user.email_address, password: "wrong", name: "x" }, as: :json }
        end

        run_test! { expect(user.api_tokens.count).to eq(1) }
      end
    end
  end

  path "/api/v1/api_tokens/{id}" do
    parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }

    delete "Revoke one of the current user's API tokens" do
      operationId "revokeApiToken"
      tags "Account"
      description "It stops working at once, the token of this request included."
      produces "application/json"
      security [ { bearer: [] } ]
      let(:token) { create(:api_token, user: user) }
      let(:id) { token.id }

      response "204", "revoked" do
        run_test! { expect(token.reload).to be_revoked }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test! { expect(token.reload).not_to be_revoked }
      end

      response "404", "unknown token, or the token of another user" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:token) { create(:api_token) }

        run_test! { expect(token.reload).not_to be_revoked }
      end
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/VariableName, RSpec/MultipleMemoizedHelpers
