require "swagger_helper"
# rubocop:disable RSpec/ScatteredSetup, RSpec/MultipleMemoizedHelpers -- rswag response groups each need their own setup

RSpec.describe "API v1 magic link" do
  let!(:user) { create(:user) }
  let(:verifier) { SecureRandom.urlsafe_base64(32) }
  let(:code_challenge) { Base64.urlsafe_encode64(OpenSSL::Digest::SHA256.digest(verifier), padding: false) }

  path "/api/v1/magic_link" do
    post "Email a sign-in link" do
      operationId "requestMagicLink"
      tags "Session"
      description <<~TEXT.squish
        Starts a sign-in without password, protected like PKCE (RFC 7636, method S256). The client keeps a random `code_verifier` and sends its
        challenge. The emailed link opens a page of this server; once the user confirms there, the page opens
        `#{NativeSignIn::REDIRECT_URI}?code=...`. The client exchanges that code with its verifier. The link works once and expires after 15 minutes.
        The answer is the same whether or not the account exists. Limited per IP address (5 per 15 minutes) and per email address (3 per 15 minutes),
        shared with the web form.
      TEXT
      consumes "application/json"
      produces "application/json"
      security []
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/MagicLinkRequest" }
      let(:payload) { { email_address: user.email_address, code_challenge: code_challenge } }

      response "202", "accepted; the email only goes out if an active account exists" do
        run_test! { |response| expect(response.body).to be_empty }
      end

      response "400", "missing or blank field" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { email_address: user.email_address } }

        run_test!
      end

      response "404", "this server does not send email (`magic_link_unavailable`): sign in with a password" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { allow(Snugread).to receive(:mail_configured?).and_return(false) }

        run_test! { |response| expect(response.parsed_body.dig("error", "code")).to eq("magic_link_unavailable") }
      end

      response "409", "the server has no account yet (`setup_required`): finish the setup in a browser" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { payload && User.destroy_all }

        run_test! { |response| expect(response.parsed_body.dig("error", "code")).to eq("setup_required") }
      end

      response "422", "the challenge is not a base64url SHA-256" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { email_address: "ghost@example.com", code_challenge: "too short" } }

        run_test! { |response| expect(response.parsed_body.dig("error", "details").keys).to eq([ "code_challenge" ]) }
      end

      response "429", "too many requests" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { 3.times { post "/api/v1/magic_link", params: payload, as: :json } }

        run_test! { |response| expect(response.parsed_body.dig("error", "code")).to eq("rate_limited") }
      end
    end
  end

  path "/api/v1/magic_link/exchange" do
    post "Exchange the code of a confirmed sign-in link for a token" do
      operationId "exchangeMagicLinkCode"
      tags "Session"
      description "The code works once and expires after 2 minutes. A wrong verifier does not use it up."
      consumes "application/json"
      produces "application/json"
      security []
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/MagicLinkExchange" }
      let(:code) { NativeSignIn.new(user, code_challenge).confirm }
      let(:payload) { { code: code, code_verifier: verifier, name: "Pixel 10" } }

      response "201", "the new token" do
        schema "$ref" => "#/components/schemas/SessionToken"

        run_test! do |response|
          expect(ApiToken.authenticate(response.parsed_body["token"])).to have_attributes(user: user, name: "Pixel 10")
          expect(response.headers["Cache-Control"]).to eq("no-store")
        end
      end

      response "400", "missing or blank field" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { code: code, name: "Pixel 10" } }

        run_test!
      end

      response "401", "invalid, expired or already used code, wrong verifier, or disabled user (`invalid_code`)" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { super().merge(code_verifier: SecureRandom.urlsafe_base64(32)) }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "code")).to eq("invalid_code")
          expect(ApiToken.count).to eq(0)
        end
      end

      response "409", "the server has no account yet (`setup_required`)" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { payload && User.destroy_all }

        run_test!
      end

      response "422", "invalid token name; the code can be used again" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { super().merge(name: "x" * 101) }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "details").keys).to eq([ "name" ])
          expect(exchange(name: "Pixel 10")).to have_http_status(:created)
        end
      end

      response "429", "too many attempts" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { 10.times { post "/api/v1/magic_link/exchange", params: payload.merge(code: "nope"), as: :json } }

        run_test!
      end
    end
  end

  def exchange(**changes)
    post "/api/v1/magic_link/exchange", params: { code: changes[:code] || code, code_verifier: verifier, name: "Pixel 10" }.merge(changes), as: :json
    response
  end

  describe "the language of its errors" do
    def message(path, **params)
      post "/api/v1/#{path}", params: params, headers: { "Accept-Language" => "fr" }, as: :json
      response.parsed_body.dig("error", "message")
    end

    it "follows Accept-Language when a link is requested", :aggregate_failures do
      expect(message("magic_link", email_address: user.email_address, code_challenge: "short")).to eq("Valeur invalide : code_challenge")
      expect(response.parsed_body.dig("error", "details", "code_challenge")).to eq([ "doit être le SHA-256 du code_verifier, en base64url sans remplissage" ])

      allow(Snugread).to receive(:mail_configured?).and_return(false)
      expect(message("magic_link", email_address: user.email_address, code_challenge: code_challenge)).to eq("Ce serveur n’envoie pas d’e-mails")
    end

    it "follows Accept-Language when a code is exchanged", :aggregate_failures do
      expect(message("magic_link/exchange", code: "nope", code_verifier: verifier, name: "x")).to eq("Code invalide, expiré ou déjà utilisé")

      9.times { message("magic_link/exchange", code: "nope", code_verifier: verifier, name: "x") }
      expect(message("magic_link/exchange", code: "nope", code_verifier: verifier, name: "x")).to eq("Trop de requêtes")
    end
  end

  describe "request" do
    def request_link(email)
      post "/api/v1/magic_link", params: { email_address: email, code_challenge: code_challenge }, as: :json
      response
    end

    it "leads from the email to a token" do
      expect { request_link(user.email_address) }.to have_enqueued_mail(MagicLinkMailer, :sign_in_link).with(user, code_challenge: code_challenge)
      post MagicLinkMailer.sign_in_link(user, code_challenge: code_challenge).text_part.body.to_s[%r{/native_sign_in/\S+}]
      code = Rack::Utils.parse_query(URI(Nokogiri::HTML(response.body).at_css("a[href^='snugread:']")["href"]).query)["code"]

      expect(exchange(code: code, code_verifier: "w" * 43)).to have_http_status(:unauthorized)
      expect(exchange(code: code)).to have_http_status(:created)
    end

    it "answers identically for unknown and disabled emails without sending anything" do
      [ "ghost@example.com", create(:user, :disabled).email_address ].each do |email|
        expect { request_link(email) }.not_to have_enqueued_mail
        expect(response).to have_http_status(:accepted)
        expect(response.body).to be_empty
      end
    end

    it "shares its limits with the web form" do
      3.times { post magic_link_path, params: { email_address: user.email_address } }
      expect(request_link(user.email_address.upcase)).to have_http_status(:too_many_requests)
      2.times { request_link("u#{_1}@example.com") }
      expect(request_link("other@example.com")).to have_http_status(:too_many_requests)
    end
  end

  describe "exchange" do
    let(:code) { NativeSignIn.new(user, code_challenge).confirm }

    it "works once" do
      expect(exchange).to have_http_status(:created)
      expect(exchange).to have_http_status(:unauthorized)
      expect(user.api_tokens.count).to eq(1)
    end

    it "refuses an expired code" do
      code
      travel 3.minutes
      expect(exchange).to have_http_status(:unauthorized)
    end

    it "refuses a user disabled after confirming" do
      code
      user.update!(disabled_at: Time.current)
      expect(exchange).to have_http_status(:unauthorized)
    end

    it "refuses the token of the emailed link: the user has to confirm first" do
      expect(exchange(code: NativeSignIn.new(user, code_challenge).link_token)).to have_http_status(:unauthorized)
    end
  end
end
# rubocop:enable RSpec/ScatteredSetup, RSpec/MultipleMemoizedHelpers
