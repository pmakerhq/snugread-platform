require "rails_helper"

RSpec.describe "Admin users" do
  let!(:admin) { create(:user, :admin) }

  context "when signed in as admin" do
    before { sign_in_as(admin) }

    it "lists users" do
      create(:user, email_address: "member@example.com")
      get admin_users_path
      expect(response.body).to include("member@example.com")
    end

    it "links to the jobs dashboard only when its credentials are set" do
      get admin_users_path
      expect(response.body).not_to include('href="/jobs"')

      stub_const("ENV", ENV.to_h.merge("MISSION_CONTROL_USER" => "ops", "MISSION_CONTROL_PASSWORD" => "secret"))
      get admin_users_path
      expect(response.body).to include('href="/jobs"')
    end

    it "creates an invited user and shows a single-use link" do
      expect { post admin_users_path, params: { user: { email_address: "New@Example.com", role: "member" } } }.to change(User, :count).by(1)
      expect(response).to redirect_to(admin_users_path)
      follow_redirect!
      link = CGI.unescapeHTML(response.body[%r{value="(http://www\.example\.com/invitations/[^"]+)"}, 1].to_s)
      expect(link).to be_present
      get link
      expect(response).to have_http_status(:ok)
    end

    it "rejects an invalid new user" do
      post admin_users_path, params: { user: { email_address: "bad", role: "member" } }
      expect(response).to have_http_status(:unprocessable_content)
    end

    it "only permits email and role" do
      post admin_users_path, params: { user: { email_address: "x@example.com", role: "admin", disabled_at: Time.current } }
      expect(User.find_by(email_address: "x@example.com")).to be_active
    end

    it "changes a role" do
      member = create(:user)
      patch admin_user_path(member), params: { user: { role: "admin" } }
      expect(member.reload).to be_admin
    end

    it "refuses to demote the last admin" do
      patch admin_user_path(admin), params: { user: { role: "member" } }
      expect(response).to have_http_status(:unprocessable_content)
      expect(admin.reload).to be_admin
    end

    it "renders the edit and new forms" do
      get new_admin_user_path
      expect(response).to have_http_status(:ok)
      get edit_admin_user_path(admin)
      expect(response).to have_http_status(:ok)
    end
  end

  context "when signed in as member" do
    before { sign_in_as(create(:user)) }

    it "gets 404 everywhere" do
      get admin_users_path
      expect(response).to have_http_status(:not_found)
      get new_admin_user_path
      expect(response).to have_http_status(:not_found)
      post admin_users_path, params: { user: { email_address: "x@example.com", role: "admin" } }
      expect(response).to have_http_status(:not_found)
      patch admin_user_path(admin), params: { user: { role: "member" } }
      expect(response).to have_http_status(:not_found)
      post admin_user_disablement_path(admin)
      expect(response).to have_http_status(:not_found)
    end
  end

  context "when signed out" do
    it "redirects to sign in" do
      get admin_users_path
      expect(response).to redirect_to(new_session_path)
    end
  end
end
