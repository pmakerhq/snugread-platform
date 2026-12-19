require "swagger_helper"

RSpec.describe "API v1 me" do
  path "/api/v1/me" do
    get "Current user" do
      tags "Account"
      produces "application/json"
      security [ { bearer: [] } ]

      let(:user) { create(:user, :admin) }
      let(:plaintext) { ApiToken.generate(user: user, name: "spec").last }
      let(:Authorization) { "Bearer #{plaintext}" } # rubocop:disable RSpec/VariableName

      response "200", "the user behind the token" do
        schema type: :object, required: %w[ id email_address role locale ],
          properties: { id: { type: :integer }, email_address: { type: :string }, role: { type: :string }, locale: { type: :string } }

        run_test! do |response|
          expect(JSON.parse(response.body)).to eq("id" => user.id, "email_address" => user.email_address, "role" => "admin", "locale" => "en")
        end

        it "records last use" do |example|
          submit_request(example.metadata)
          expect(ApiToken.last.last_used_at).to be_present
        end
      end

      response "401", "missing, malformed, unknown or revoked token, or disabled user" do
        schema "$ref" => "#/components/schemas/error"
        let(:Authorization) { "Bearer unknown" } # rubocop:disable RSpec/VariableName

        run_test! do |response|
          expect(response.headers["WWW-Authenticate"]).to start_with("Bearer")
          expect(JSON.parse(response.body)).to eq("error" => { "code" => "unauthorized", "message" => "Invalid or missing API token" })
        end
      end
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
