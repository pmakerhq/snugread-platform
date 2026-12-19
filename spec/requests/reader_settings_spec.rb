require "rails_helper"

RSpec.describe "Reader settings", type: :request do
  let!(:user) { create(:user) }

  context "when signed out" do
    it "redirects to sign-in" do
      patch reader_settings_path, params: { reader_settings: { theme: "dark" } }
      expect(response).to redirect_to(new_session_path)
    end
  end

  context "when signed in" do
    before { sign_in_as(user) }

    it "saves the settings as JSON and answers 204" do
      patch reader_settings_path, params: { reader_settings: { font: "serif", font_size: 140, theme: "dark", margins: "wide" } }, as: :json

      expect(response).to have_http_status(:no_content)
      expect(user.reload).to have_attributes(font: "serif", font_size: 140, theme: "dark", margins: "wide")
    end

    it "saves form params and redirects back" do
      patch reader_settings_path, params: { reader_settings: { font_size: "120" } }, headers: { "HTTP_REFERER" => "http://www.example.com/books/1/reader" }

      expect(response).to redirect_to("/books/1/reader")
      expect(user.reload.font_size).to eq(120)
    end

    it "keeps the settings that are not sent" do
      patch reader_settings_path, params: { reader_settings: { theme: "dark" } }, as: :json
      patch reader_settings_path, params: { reader_settings: { margins: "narrow" } }, as: :json

      expect(user.reload).to have_attributes(theme: "dark", margins: "narrow")
    end

    it "rejects invalid values with 422 and saves nothing" do
      patch reader_settings_path, params: { reader_settings: { font_size: 999, theme: "dark" } }, as: :json

      expect(response).to have_http_status(:unprocessable_content)
      expect(user.reload.reader_settings).to eq({})
    end

    it "rejects invalid values in HTML too" do
      patch reader_settings_path, params: { reader_settings: { font: "comic_sans" } }

      expect(response).to have_http_status(:unprocessable_content)
    end

    it "ignores unknown keys and never touches another user" do
      other = create(:user)
      patch reader_settings_path, params: { reader_settings: { theme: "dark", user_id: other.id, role: "admin" } }, as: :json

      expect(response).to have_http_status(:no_content)
      expect(user.reload.reader_settings).to eq({ "theme" => "dark" })
      expect(other.reload.reader_settings).to eq({})
    end
  end
end
