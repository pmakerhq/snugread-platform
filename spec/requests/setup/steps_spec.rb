require "rails_helper"

RSpec.describe "Setup wizard", :library_roots do
  let(:admin_params) { { user: { email_address: "root@example.com", password: "correct horse battery", password_confirmation: "correct horse battery" } } }

  context "without any user" do
    it "redirects every page to the wizard, which resumes at the first step" do
      get new_session_path
      expect(response).to redirect_to(setup_resume_path)
      get root_path
      follow_redirect!
      expect(response).to redirect_to(setup_path(:welcome))
    end

    it "renders the welcome and admin steps but not the later ones" do
      get setup_path(:welcome)
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Step 1 of 5")
      get setup_path(:admin_account)
      expect(response).to have_http_status(:ok)
      get setup_path(:library)
      expect(response).to redirect_to(setup_path(:welcome))
    end

    it "remembers the language picked on the welcome step" do
      put setup_path(:welcome), params: { locale: "fr" }
      expect(response).to redirect_to(setup_path(:admin_account))
      post_admin
      expect(User.last.locale).to eq("fr")
    end

    it "returns 404 for an unknown step" do
      get setup_path("nope")
      expect(response).to have_http_status(:not_found)
    end

    it "ignores an unknown language" do
      put setup_path(:welcome), params: { locale: "xx" }
      get setup_path(:admin_account)
      expect(response.body).to include("Create your admin account")
    end

    it "creates an onboarded admin, signs them in and moves to the library step" do
      expect { post_admin }.to change(User, :count).by(1)
      expect(User.last).to be_admin
      expect(User.last).to be_onboarded
      expect(response).to redirect_to(setup_path(:library))
    end

    it "re-renders on invalid input" do
      admin_params[:user][:password_confirmation] = "different"
      post_admin
      expect(response).to have_http_status(:unprocessable_content)
      expect(User.count).to eq(0)
    end

    it "rate limits the admin creation" do
      admin_params[:user][:password_confirmation] = "different"
      11.times { post_admin }
      expect(response).to redirect_to(setup_path(:admin_account))
    end
  end

  context "when a user exists and nobody is signed in" do
    before { create(:user) }

    it "returns 404 for every step" do
      get setup_resume_path
      expect(response).to have_http_status(:not_found)
      get setup_path(:welcome)
      expect(response).to have_http_status(:not_found)
    end

    it "does not create another admin and sends the loser of a race to sign in" do
      expect { post_admin }.not_to change(User, :count)
      expect(response).to redirect_to(new_session_path)
    end
  end

  context "when a member is signed in" do
    it "returns 404" do
      user = create(:user)
      sign_in_as user
      get setup_path(:library)
      expect(response).to have_http_status(:not_found)
    end
  end

  context "with the admin signed in and no library" do
    before do
      post_admin
      follow_redirect!
    end

    it "offers only the library step" do
      expect(response).to have_http_status(:ok)
      get setup_path(:import)
      expect(response).to redirect_to(setup_path(:library))
    end

    it "creates a managed library, then imports and finishes" do
      expect { put setup_path(:library), params: { library: { name: "Novels", kind: "managed" } } }.to change(Library, :count).by(1)
      expect(response).to redirect_to(setup_path(:import))
      get setup_path(:import)
      expect(response.body).to include("Bring in your books")
      put setup_path(:import)
      expect(response).to redirect_to(setup_path(:done))
      get setup_path(:done)
      expect(response.body).to include("Novels")
      put setup_path(:done)
      expect(response).to redirect_to(admin_library_path(Library.last))
      get setup_path(:welcome)
      expect(response).to have_http_status(:not_found)
    end

    it "resumes at the import step after signing out and back in, then at done" do # rubocop:disable RSpec/ExampleLength
      put setup_path(:library), params: { library: { name: "Novels", kind: "managed" } }
      delete session_path
      post session_path, params: { email_address: "root@example.com", password: "correct horse battery" }
      follow_redirect!
      expect(response).to redirect_to(setup_path(:import))
      put setup_path(:import)
      delete session_path
      post session_path, params: { email_address: "root@example.com", password: "correct horse battery" }
      follow_redirect!
      expect(response).to redirect_to(setup_path(:done))
      put setup_path(:done)
      delete session_path
      post session_path, params: { email_address: "root@example.com", password: "correct horse battery" }
      expect(response).to redirect_to(root_path)
      get setup_path(:done)
      expect(response).to have_http_status(:not_found)
    end

    it "validates an external path against the allowed roots" do
      put setup_path(:library), params: { library: { name: "Elsewhere", kind: "external", path: "/etc" } }
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("outside the allowed folders")
      expect(Library.count).to eq(0)
    end

    it "creates a read-only external library" do
      external_root.join("novels").mkpath
      put setup_path(:library), params: { library: { name: "Novels", kind: "external", path: external_root.join("novels").to_s } }
      expect(Library.last).to be_external.and have_attributes(writable: false)
    end

    it "shows an error when the external folder disappears" do
      folder = external_root.join("novels").tap(&:mkpath)
      put setup_path(:library), params: { library: { name: "Novels", kind: "external", path: folder.to_s } }
      folder.rmdir
      get setup_path(:import)
      expect(response.body).to include("The folder cannot be read")
    end
  end

  def post_admin
    put setup_path(:admin_account), params: admin_params
  end
end
