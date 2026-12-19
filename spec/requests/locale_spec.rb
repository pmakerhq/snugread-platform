require "rails_helper"

RSpec.describe "Locale resolution" do
  before { create(:user) }

  def lang
    response.body[/<html lang="(\w+)"/, 1]
  end

  it "follows the browser language when signed out" do
    get new_session_path, headers: { "Accept-Language" => "fr-CA,fr;q=0.9,en;q=0.8" }
    expect(lang).to eq("fr")
    expect(response.body).to include("Se connecter")
  end

  it "honours quality values" do
    get new_session_path, headers: { "Accept-Language" => "de;q=0.9,en;q=0.8,fr;q=0.5" }
    expect(lang).to eq("en")
  end

  it "falls back to English for unsupported, missing or malformed headers" do
    [ "de-DE", nil, ";;;q=,,fr;q=abc", "fr;q=0" ].each do |header|
      get new_session_path, headers: { "Accept-Language" => header }.compact
      expect(lang).to eq("en"), "header #{header.inspect}"
    end
  end

  context "when signed in" do
    let(:user) { create(:user, locale: "fr") }

    before { sign_in_as(user) }

    it "prefers the saved locale over the browser" do
      get root_path, headers: { "Accept-Language" => "en" }
      expect(lang).to eq("fr")
    end

    it "uses the browser when the preference is automatic" do
      user.update!(locale: nil)
      get root_path, headers: { "Accept-Language" => "fr" }
      expect(lang).to eq("fr")
    end
  end

  it "rejects an unsupported stored locale" do
    expect(build(:user, locale: "de")).not_to be_valid
    expect(build(:user, locale: nil)).to be_valid
  end
end
