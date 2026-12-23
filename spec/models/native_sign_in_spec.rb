require "rails_helper"

RSpec.describe NativeSignIn do
  let(:user) { create(:user) }
  let(:verifier) { "v" * 43 }
  let(:challenge) { [ OpenSSL::Digest::SHA256.digest(verifier) ].pack("m0").tr("+/", "-_").delete("=") }
  let(:sign_in) { described_class.new(user, challenge) }

  it "carries the user and the challenge through the link, then through the code" do
    link = described_class.find_by_link_token(sign_in.link_token)
    expect(link).to have_attributes(user: user, code_challenge: challenge)
    expect(described_class.find_by_code(link.confirm)).to have_attributes(user: user, code_challenge: challenge)
  end

  it "confirms once and invalidates every pending link" do
    first, second = Array.new(2) { described_class.find_by_link_token(sign_in.link_token) }
    expect(first.confirm).to be_present
    expect(second.confirm).to be_nil
    expect(described_class.find_by_link_token(sign_in.link_token)).to be_nil
  end

  it "keeps links, codes and web magic links apart" do
    link_token = sign_in.link_token
    expect(described_class.find_by_code(link_token)).to be_nil
    expect(User.find_by_magic_link_token(link_token)).to be_nil
    expect(described_class.find_by_link_token(user.generate_token_for(:magic_link))).to be_nil

    code = sign_in.confirm
    expect(described_class.find_by_link_token(code)).to be_nil
    expect(User.find_by_magic_link_token(code)).to be_nil
  end

  it "expires links after 15 minutes and codes after 2" do
    link_token = sign_in.link_token
    travel(16.minutes) { expect(described_class.find_by_link_token(link_token)).to be_nil }
    code = sign_in.confirm
    travel(3.minutes) { expect(described_class.find_by_code(code)).to be_nil }
  end

  it "refuses a disabled user, a tampered token and garbage" do
    link_token = sign_in.link_token
    expect(described_class.find_by_link_token("#{link_token}x")).to be_nil
    expect(described_class.find_by_link_token("nope")).to be_nil
    user.update!(disabled_at: Time.current)
    expect(described_class.find_by_link_token(link_token)).to be_nil
  end

  it "accepts only the verifier behind the challenge" do
    expect(sign_in).to be_verified_by(verifier)
    expect(sign_in).not_to be_verified_by("w" * 43)
    expect(sign_in).not_to be_verified_by(challenge)
  end

  it "matches the example of RFC 7636" do
    sign_in = described_class.new(user, "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
    expect(sign_in).to be_verified_by("dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk")
  end

  it "refuses a verifier shorter than the 43 characters of the RFC" do
    short = described_class.new(user, Base64.urlsafe_encode64(OpenSSL::Digest::SHA256.digest("short"), padding: false))
    expect(short).not_to be_verified_by("short")
  end
end
