require "swagger_helper"
# rubocop:disable RSpec/ScatteredSetup, RSpec/MultipleMemoizedHelpers -- rswag response groups each need their own setup

RSpec.describe "API v1 me" do
  path "/api/v1/me" do
    get "Current user" do
      operationId "getCurrentUser"
      tags "Account"
      produces "application/json"
      security [ { bearer: [] } ]

      let(:user) { create(:user, :admin) }
      let(:plaintext) { ApiToken.generate(user: user, name: "spec").last }
      let(:Authorization) { "Bearer #{plaintext}" } # rubocop:disable RSpec/VariableName

      response "200", "the user behind the token" do
        schema "$ref" => "#/components/schemas/User"

        run_test! do |response|
          expect(JSON.parse(response.body)).to eq("id" => user.id, "email_address" => user.email_address, "role" => "admin", "name" => nil, "locale" => "en", "automatic_locale" => true)
        end

        it "records last use" do |example|
          submit_request(example.metadata)
          expect(ApiToken.last.last_used_at).to be_present
        end
      end

      response "401", "missing, malformed, unknown or revoked token, or disabled user" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer unknown" } # rubocop:disable RSpec/VariableName

        run_test! do |response|
          expect(response.headers["WWW-Authenticate"]).to start_with("Bearer")
          expect(JSON.parse(response.body)).to eq("error" => { "code" => "unauthorized", "message" => "Invalid or missing API token" })
        end
      end
    end

    patch "Update the current user" do
      operationId "updateCurrentUser"
      tags "Account"
      description "The language of the account, and the name other readers see. Reader settings have their own operation."
      consumes "application/json"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/AccountUpdate" }

      let(:user) { create(:user) }
      let(:plaintext) { ApiToken.generate(user: user, name: "spec").last }
      let(:Authorization) { "Bearer #{plaintext}" } # rubocop:disable RSpec/VariableName
      let(:payload) { { locale: "fr" } }

      response "200", "the updated user" do
        schema "$ref" => "#/components/schemas/User"

        run_test! do |response|
          expect(response.parsed_body).to include("locale" => "fr", "automatic_locale" => false)
          expect(user.reload.locale).to eq("fr")
        end
      end

      response "200", "auto clears the choice", document: false do
        let(:payload) { { locale: "auto" } }
        before { user.update!(locale: "fr") }

        run_test! do |response|
          expect(response.parsed_body).to include("locale" => "en", "automatic_locale" => true)
          expect(user.reload.locale).to be_nil
        end
      end

      response "200", "null and unknown fields change nothing", document: false do
        let(:payload) { { locale: nil, role: "admin", email_address: "other@example.com" } }
        before { user.update!(locale: "fr") }

        run_test! { expect(user.reload).to have_attributes(locale: "fr", role: "member", email_address: user.email_address) }
      end

      response "200", "a name for what the user shares", document: false do
        let(:payload) { { name: " Ana " } }

        run_test! { |response| expect(response.parsed_body).to include("name" => "Ana", "automatic_locale" => true) }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer unknown" } # rubocop:disable RSpec/VariableName

        run_test!
      end

      response "422", "unsupported language" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { locale: "de" } }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "details").keys).to eq([ "locale" ])
          expect(user.reload.locale).to be_nil
        end
      end
    end
  end

  describe "language" do
    let(:headers) { { "Authorization" => "Bearer #{ApiToken.generate(user: user, name: "spec").last}" } }
    let(:user) { create(:user, locale: "fr") }

    it "is the user's, in errors raised by the action too", :aggregate_failures do
      get "/api/v1/me", headers: headers.merge("Accept-Language" => "en")
      expect(response.parsed_body["locale"]).to eq("fr")
      get "/api/v1/books/0", headers: headers
      expect(response.parsed_body.dig("error", "message")).to eq("Introuvable : Livre")
      post "/api/v1/highlights", params: { book_id: create(:book, status: "ready").id, text: "" }, headers: headers, as: :json
      expect(response.parsed_body.dig("error", "details", "text")).to eq([ I18n.t("errors.messages.blank", locale: :fr) ])
      expect(I18n.locale).to eq(:en)
    end

    it "refuses an invalid token in the language of Accept-Language" do
      get "/api/v1/me", headers: { "Authorization" => "Bearer nope", "Accept-Language" => "fr" }
      expect(response.parsed_body.dig("error", "message")).to eq("Jeton d’API invalide ou manquant")
    end

    it "follows Accept-Language, then the default, when the user chose none", :aggregate_failures do
      user.update!(locale: nil)
      get "/api/v1/me", headers: headers.merge("Accept-Language" => "fr-CA,en;q=0.5")
      expect(response.parsed_body["locale"]).to eq("fr")
      get "/api/v1/me", headers: headers
      expect(response.parsed_body["locale"]).to eq("en")
    end
  end

  describe "authentication failures" do
    let(:user) { create(:user) }
    let!(:token_and_plaintext) { ApiToken.generate(user: user, name: "spec") }
    let(:token) { token_and_plaintext.first }
    let(:plaintext) { token_and_plaintext.last }

    def expect_unauthorized
      expect(response).to have_http_status(:unauthorized)
      expect(response.headers["WWW-Authenticate"]).to start_with("Bearer")
      expect(response.parsed_body).to eq("error" => { "code" => "unauthorized", "message" => "Invalid or missing API token" })
    end

    it "rejects every malformed or invalid variant with the same body" do
      [ {}, { "Authorization" => "Bearer" }, { "Authorization" => "Bearer " }, { "Authorization" => "Token token=" },
        { "Authorization" => "Basic abc" }, { "Authorization" => "Bearer nope" } ].each do |headers|
        get "/api/v1/me", headers: headers
        expect_unauthorized
      end
    end

    it "rejects a revoked token on the very next request" do
      get "/api/v1/me", headers: { "Authorization" => "Bearer #{plaintext}" }
      expect(response).to have_http_status(:ok)
      token.revoke!
      get "/api/v1/me", headers: { "Authorization" => "Bearer #{plaintext}" }
      expect_unauthorized
    end

    it "rejects the token of a disabled user" do
      user.update!(disabled_at: Time.current)
      get "/api/v1/me", headers: { "Authorization" => "Bearer #{plaintext}" }
      expect_unauthorized
    end

    it "ignores the web session cookie" do
      sign_in_as(user)
      get "/api/v1/me"
      expect_unauthorized
    end
  end
end
# rubocop:enable RSpec/ScatteredSetup, RSpec/MultipleMemoizedHelpers
