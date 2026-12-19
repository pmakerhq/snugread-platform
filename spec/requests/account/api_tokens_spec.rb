require "rails_helper"

RSpec.describe "Account API tokens" do
  let(:user) { create(:user) }

  it "requires sign in" do
    user
    get account_api_tokens_path
    expect(response).to redirect_to(new_session_path)
  end

  context "when signed in" do
    before { sign_in_as(user) }

    it "shows the empty state" do
      get account_api_tokens_path
      expect(response.body).to include("No tokens yet").and include("/api-docs")
    end

    it "creates a token and shows the plaintext once, not stored in flash or cookies" do
      post account_api_tokens_path, params: { api_token: { name: "Backup" } }
      expect(response).to have_http_status(:created)
      plaintext = response.body[/snugread_[1-9A-HJ-NP-Za-km-z]{32}/]
      expect(plaintext).to be_present
      expect(response.headers["Cache-Control"]).to include("no-store")
      expect(response.headers["Set-Cookie"].to_s).not_to include(plaintext)
      expect(ApiToken.last.token_digest).to eq(ApiToken.digest(plaintext))

      get account_api_tokens_path
      expect(response.body).to include("Backup")
      expect(response.body).not_to include(plaintext)
    end

    it "rejects a blank name" do
      expect { post account_api_tokens_path, params: { api_token: { name: "" } } }.not_to change(ApiToken, :count)
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "revokes its own token" do
      token = ApiToken.generate(user: user, name: "Old").first
      delete account_api_token_path(token)
      expect(response).to redirect_to(account_api_tokens_path)
      expect(token.reload).to be_revoked
    end

    it "lists only its own tokens and answers 404 on someone else's" do
      other = create(:api_token, name: "Not mine")
      get account_api_tokens_path
      expect(response.body).not_to include("Not mine")
      delete account_api_token_path(other)
      expect(response).to have_http_status(:not_found)
      expect(other.reload).not_to be_revoked
    end
  end
end
