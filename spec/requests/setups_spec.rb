require "rails_helper"

RSpec.describe "Setup" do
  let(:params) { { user: { email_address: "root@example.com", password: "correct horse battery", password_confirmation: "correct horse battery" } } }

  context "without any user" do
    it "redirects every page to setup" do
      get new_session_path
      expect(response).to redirect_to(setup_path)
      get root_path
      expect(response).to redirect_to(setup_path)
    end

    it "renders the form" do
      get setup_path
      expect(response).to have_http_status(:ok)
    end

    it "creates the admin and signs them in" do
      expect { post setup_path, params: params }.to change(User, :count).by(1)
      expect(User.last).to be_admin
      expect(response).to redirect_to(root_path)
      follow_redirect!
      expect(response).to have_http_status(:ok)
    end

    it "re-renders on invalid input" do
      params[:user][:password_confirmation] = "different"
      post setup_path, params: params
      expect(response).to have_http_status(:unprocessable_content)
      expect(User.count).to eq(0)
    end
  end

  context "when a user exists" do
    before { create(:user) }

    it "returns 404" do
      get setup_path
      expect(response).to have_http_status(:not_found)
    end

    it "does not create another admin and sends the loser of a race to sign in" do
      expect { post setup_path, params: params }.not_to change(User, :count)
      expect(response).to redirect_to(new_session_path)
    end
  end
end
