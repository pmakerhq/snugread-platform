require "rails_helper"

RSpec.describe "Magic links" do
  let!(:user) { create(:user) }

  def token_for(user) = user.generate_token_for(:magic_link)

  describe "request" do
    it "emails an active user and confirms" do
      expect { post magic_link_path, params: { email_address: user.email_address } }.to have_enqueued_mail(MagicLinkMailer, :sign_in_link)
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("a sign-in link is on its way")
      expect(response.body).to include('role="status"')
    end

    it "answers identically for unknown and disabled emails without sending anything" do
      post magic_link_path, params: { email_address: user.email_address }
      known = response.body.sub(/name="authenticity_token"[^>]*/, "")
      disabled = create(:user, :disabled)
      [ "ghost@example.com", disabled.email_address ].each do |email|
        expect { post magic_link_path, params: { email_address: email } }.not_to have_enqueued_mail
        expect(response).to have_http_status(:ok)
        expect(response.body.sub(/name="authenticity_token"[^>]*/, "")).to eq(known)
      end
    end

    it "rate limits per IP" do
      5.times { post magic_link_path, params: { email_address: "u#{_1}@example.com" } }
      post magic_link_path, params: { email_address: "other@example.com" }
      expect(response).to have_http_status(:too_many_requests)
      expect(response.body).to include("a sign-in link is on its way")
    end

    it "rate limits per email" do
      3.times { post magic_link_path, params: { email_address: user.email_address } }
      expect { post magic_link_path, params: { email_address: user.email_address.upcase } }.not_to have_enqueued_mail
      expect(response).to have_http_status(:too_many_requests)
    end
  end

  describe "link" do
    it "does not sign in on GET" do
      get magic_link_token_path(token_for(user))
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Sign in as #{user.email_address}")
      get root_path
      expect(response).to redirect_to(new_session_path)
    end

    it "signs in on POST, once" do
      token = token_for(user)
      post magic_link_token_path(token)
      expect(response).to redirect_to(root_url)
      get root_path
      expect(response).to have_http_status(:ok)

      delete session_path
      post magic_link_token_path(token)
      expect(response).to have_http_status(:gone)
      get root_path
      expect(response).to redirect_to(new_session_path)
    end

    it "invalidates every pending link once one is used" do
      first = token_for(user)
      second = token_for(user)
      post magic_link_token_path(first)
      get magic_link_token_path(second)
      expect(response).to have_http_status(:gone)
      expect(response.body).to include("Request a new link")
    end

    it "rejects an expired token" do
      token = token_for(user)
      travel 16.minutes
      post magic_link_token_path(token)
      expect(response).to have_http_status(:gone)
    end

    it "refuses a user disabled after the link was sent" do
      token = token_for(user)
      create(:user, :admin)
      user.disable!
      post magic_link_token_path(token)
      expect(response).to have_http_status(:gone)
    end

    it "returns to the page that required sign-in" do
      get admin_users_path
      post magic_link_token_path(token_for(user))
      expect(response).to redirect_to("http://www.example.com#{admin_users_path}")
    end
  end

  context "when mail is not configured" do
    before { allow(Snugread).to receive(:mail_configured?).and_return(false) }

    it "returns 404 everywhere and hides the sign-in link" do
      get new_magic_link_path
      expect(response).to have_http_status(:not_found)
      post magic_link_path, params: { email_address: user.email_address }
      expect(response).to have_http_status(:not_found)
      get magic_link_token_path(token_for(user))
      expect(response).to have_http_status(:not_found)
      post magic_link_token_path(token_for(user))
      expect(response).to have_http_status(:not_found)

      get new_session_path
      expect(response.body).not_to include(new_magic_link_path)
      expect(response.body).not_to include(new_password_path)
    end
  end

  it "shows the sign-in link when mail is configured" do
    get new_session_path
    expect(response.body).to include(new_magic_link_path)
  end
end
