require "rails_helper"

RSpec.describe "Accounts" do
  let!(:user) { create(:user) }

  it "redirects guests to sign in" do
    get edit_account_path
    expect(response).to redirect_to(new_session_path)
    patch account_path, params: { user: { locale: "fr" } }
    expect(response).to redirect_to(new_session_path)
  end

  context "when signed in" do
    before { sign_in_as(user) }

    it "shows the language form" do
      get edit_account_path
      expect(response).to have_http_status(:ok)
      expect(response.body).to include("Automatic (browser)")
    end

    it "saves the chosen language and renders in it" do
      patch account_path, params: { user: { locale: "fr" } }
      expect(response).to redirect_to(edit_account_path)
      expect(user.reload.locale).to eq("fr")
      expect(flash[:notice]).to eq("Compte mis à jour")
      follow_redirect!
      expect(response.body).to include('<html lang="fr"')
    end

    it "resets to automatic with a blank value" do
      user.update!(locale: "fr")
      patch account_path, params: { user: { locale: "" } }
      expect(user.reload.locale).to be_nil
    end

    it "rejects an unsupported language" do
      patch account_path, params: { user: { locale: "de" } }
      expect(response).to have_http_status(:unprocessable_content)
      expect(user.reload.locale).to be_nil
    end

    it "only touches the current user" do
      other = create(:user)
      patch account_path, params: { id: other.id, user: { locale: "fr" } }
      expect(other.reload.locale).to be_nil
      expect(user.reload.locale).to eq("fr")
    end
  end
end
