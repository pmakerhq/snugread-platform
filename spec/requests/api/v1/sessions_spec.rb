require "swagger_helper"
# rubocop:disable RSpec/ScatteredSetup, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 session" do
  let!(:user) { create(:user) }
  let(:payload) { { email_address: user.email_address, password: AuthenticationHelpers::PASSWORD, name: "Pixel 10" } }

  path "/api/v1/session" do
    post "Sign in with an email address and a password" do
      operationId "createSession"
      tags "Session"
      description "Creates a named API token. It is returned only once and appears in the account's token list, where it can be revoked. " \
                  "Limited to 10 attempts per 3 minutes and IP address, shared with the web form. " \
                  "A user who has not finished the web welcome steps can sign in: they only set preferences."
      consumes "application/json"
      produces "application/json"
      security []
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/SessionCreate" }

      response "201", "the new token" do
        schema "$ref" => "#/components/schemas/SessionToken"

        run_test! do |response|
          token = ApiToken.authenticate(response.parsed_body["token"])
          expect(token).to have_attributes(user: user, name: "Pixel 10")
          expect(response.parsed_body).to eq("token" => response.parsed_body["token"], "name" => "Pixel 10")
          expect(response.headers["Cache-Control"]).to eq("no-store")
          expect(response.headers["Set-Cookie"]).to be_nil
          expect(user.sessions).to be_empty
        end
      end

      response "400", "missing or blank field" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { email_address: user.email_address, name: "Pixel 10" } }

        run_test! { |response| expect(response.parsed_body.dig("error", "code")).to eq("bad_request") }
      end

      response "401", "wrong password, unknown email address or disabled user (`invalid_credentials`)" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { super().merge(password: "nope nope nope") }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "code")).to eq("invalid_credentials")
          expect(response.headers["WWW-Authenticate"]).to start_with("Bearer")
        end
      end

      response "409", "the server has no account yet (`setup_required`): finish the setup in a browser" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { User.destroy_all }

        run_test! { |response| expect(response.parsed_body.dig("error", "code")).to eq("setup_required") }
      end

      response "422", "invalid token name" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { super().merge(name: "x" * 101) }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "details").keys).to eq([ "name" ])
          expect(ApiToken.count).to eq(0)
        end
      end

      response "429", "too many attempts" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { 10.times { post "/api/v1/session", params: { email_address: "u#{_1}@example.com", password: "nope", name: "x" }, as: :json } }

        run_test! { |response| expect(response.parsed_body.dig("error", "code")).to eq("rate_limited") }
      end
    end

    delete "Sign out" do
      operationId "deleteSession"
      tags "Session"
      description "Revokes the token that sends the request."
      produces "application/json"
      security [ { bearer: [] } ]
      let(:plaintext) { ApiToken.generate(user: user, name: "spec").last }
      let(:Authorization) { "Bearer #{plaintext}" }

      response "204", "the token no longer works" do
        let!(:other) { create(:api_token, user: user) }

        run_test! do
          expect(ApiToken.authenticate(plaintext)).to be_nil
          expect(other.reload).not_to be_revoked
          delete "/api/v1/session", headers: { "Authorization" => "Bearer #{plaintext}" }
          expect(response).to have_http_status(:unauthorized)
        end
      end

      response "401", "missing, invalid or already revoked token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end
    end
  end

  def attempt(**changes)
    post "/api/v1/session", params: payload.merge(changes), as: :json
    response
  end

  it "answers identically for a wrong password, an unknown email and a disabled user" do
    bodies = [ attempt(password: "nope nope nope"), attempt(email_address: "ghost@example.com"), attempt(email_address: create(:user, :disabled).email_address) ]
    expect(bodies.map(&:status)).to all(eq(401))
    expect(bodies.map(&:body).uniq.size).to eq(1)
    expect(ApiToken.count).to eq(0)
  end

  describe "the language of its errors" do
    def message(language = "fr", **changes)
      post "/api/v1/session", params: payload.merge(changes), headers: { "Accept-Language" => language }, as: :json
      response.parsed_body.dig("error", "message")
    end

    it "follows Accept-Language", :aggregate_failures do
      expect(message("fr-CA,en;q=0.5", password: "nope")).to eq("Adresse e-mail ou mot de passe incorrect")
      expect(message("en", password: "nope")).to eq("Invalid email address or password")
      expect(message("de", password: "nope")).to eq("Invalid email address or password")
      expect(message(password: nil)).to eq("paramètre absent, vide ou invalide : password")
      expect(message(name: "x" * 101)).to include("Nom est trop long")
    end

    it "follows Accept-Language when there is no account yet" do
      User.destroy_all
      expect(message).to eq("Ce serveur n’a pas encore de compte. Terminez l’installation dans un navigateur.")
    end

    it "follows Accept-Language when the limit is reached" do
      10.times { attempt(password: "nope") }
      expect(message).to eq("Trop de requêtes")
    end
  end

  it "shares its limit with the web form" do
    10.times { post session_path, params: { email_address: user.email_address, password: "nope nope nope" } }
    expect(attempt).to have_http_status(:too_many_requests)
  end

  it "signs in a user who has not seen the welcome steps" do
    user.update!(onboarded_at: nil)
    expect(attempt).to have_http_status(:created)
  end

  it "refuses values that are not strings without failing" do
    expect(attempt(password: { a: 1 })).to have_http_status(:bad_request)
    expect(attempt(email_address: 42)).to have_http_status(:unauthorized)
    expect(attempt(password: 42)).to have_http_status(:unauthorized)
    expect(attempt(password: "a\u0000b")).to have_http_status(:unauthorized)
  end

  it "lists the token in the account, where revoking it signs the client out" do
    plaintext = attempt.parsed_body["token"]
    sign_in_as(user)
    get account_api_tokens_path
    expect(response.body).to include("Pixel 10")
    expect(response.body).not_to include(plaintext)

    delete account_api_token_path(ApiToken.last)
    get "/api/v1/me", headers: { "Authorization" => "Bearer #{plaintext}" }
    expect(response).to have_http_status(:unauthorized)
  end
end
# rubocop:enable RSpec/ScatteredSetup, RSpec/VariableName
