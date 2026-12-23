require "rails_helper"

# == Schema Information
#
# Table name: koreader_credentials
#
#  id           :integer          not null, primary key
#  key_digest   :string(64)       not null
#  last_used_at :datetime
#  created_at   :datetime         not null
#  updated_at   :datetime         not null
#  user_id      :integer          not null
#
# Indexes
#
#  index_koreader_credentials_on_user_id  (user_id) UNIQUE
#
# Foreign Keys
#
#  user_id  (user_id => users.id) ON DELETE => cascade
#
RSpec.describe KoreaderCredential do
  let(:user) { create(:user, email_address: "nina@example.com") }
  let(:password) { described_class.generate(user) }

  def key(password) = OpenSSL::Digest::MD5.hexdigest(password)

  it "stores neither the password nor the key KOReader sends" do
    expect(password).to match(/\A[a-hjkmnp-z]{16}\z/)
    expect(described_class.sole.attributes.values.map(&:to_s)).not_to include(password, key(password))
  end

  it "signs in with the MD5 of the password, whatever the case of the email address" do
    expect(described_class.authenticate(" Nina@Example.com ", key(password)).user).to eq(user)
  end

  it "refuses the password itself, another user and a missing key" do
    expect(described_class.authenticate("nina@example.com", password)).to be_nil
    expect(described_class.authenticate(create(:user).email_address, key(password))).to be_nil
    expect(described_class.authenticate("nina@example.com", nil)).to be_nil
    expect(described_class.authenticate(nil, nil)).to be_nil
  end

  it "refuses a disabled user" do
    key = key(password)
    user.update!(disabled_at: Time.current)
    expect(described_class.authenticate("nina@example.com", key)).to be_nil
  end

  it "replaces the previous password" do
    old = key(password)
    renewed = described_class.generate(user)
    expect(described_class.count).to eq(1)
    expect(described_class.authenticate("nina@example.com", old)).to be_nil
    expect(described_class.authenticate("nina@example.com", key(renewed))).to be_present
  end
end
