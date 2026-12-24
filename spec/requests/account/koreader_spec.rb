require "rails_helper"

RSpec.describe "Account KOReader sync" do
  let(:user) { create(:user) }

  it "requires sign in" do
    user
    get account_koreader_path
    expect(response).to redirect_to(new_session_path)
  end

  context "when signed in" do
    before { sign_in_as(user) }

    it "is linked from the account page and shows what to type" do
      get edit_account_path
      expect(response.body).to include(account_koreader_path)
      get account_koreader_path, headers: { "Host" => "books.example.com" }
      expect(Nokogiri::HTML5(response.body).css("input[type=hidden][data-clipboard-target]").pluck("value")).to eq([ "http://books.example.com/koreader", user.email_address ])
      expect(response.body).to include("Create the password")
      expect(response.body).not_to include("only works on this computer")
    end

    it "uses the public address of the instance" do
      allow(Snugread::PublicUrl).to receive(:current).and_return(Snugread::PublicUrl.new(URI("https://books.example.com"), enforced: true))
      get account_koreader_path
      expect(response.body).to include('value="https://books.example.com/koreader"')
    end

    it "warns about an address no device can reach" do
      get account_koreader_path, headers: { "Host" => "localhost:3000" }
      expect(response.body).to include("only works on this computer")
    end

    it "shows the password once, stored in no cookie" do
      post account_koreader_path
      expect(response).to have_http_status(:created)
      expect(response.headers["Cache-Control"]).to include("no-store")
      password = Nokogiri::HTML5(response.body).at_css("#password input")["value"]
      expect(KoreaderCredential.authenticate(user.email_address, OpenSSL::Digest::MD5.hexdigest(password)).user).to eq(user)
      expect(response.headers["Set-Cookie"].to_s).not_to include(password)

      get account_koreader_path
      expect(response.body).not_to include(password)
      expect(response.body).to include("cannot be shown again").and include("No device yet")
    end

    it "tells the last sync, then turns off, twice without an error" do
      KoreaderCredential.generate(user)
      user.koreader_credential.touch_last_used
      create(:koreader_position, user:, device: "<Kitchen>")
      get account_koreader_path
      expect(response.body).to include("Connected").and include("from “&lt;Kitchen&gt;”")

      2.times { delete account_koreader_path }
      expect(response).to redirect_to(account_koreader_path)
      expect(KoreaderCredential.count).to eq(0)
    end
  end
end
