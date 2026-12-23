require "rails_helper"

# == Schema Information
#
# Table name: api_tokens
#
#  id           :integer          not null, primary key
#  last_used_at :datetime
#  name         :string           not null
#  revoked_at   :datetime
#  token_digest :string           not null
#  created_at   :datetime         not null
#  updated_at   :datetime         not null
#  user_id      :integer          not null
#
# Indexes
#
#  index_api_tokens_on_token_digest  (token_digest) UNIQUE
#  index_api_tokens_on_user_id       (user_id)
#
# Foreign Keys
#
#  user_id  (user_id => users.id)
#
RSpec.describe ApiToken do
  it { is_expected.to belong_to(:user) }
  it { is_expected.to validate_presence_of(:name) }

  it "limits the name to 100 characters, without blocking the revocation of an older token" do
    expect(build(:api_token, name: "x" * 101)).not_to be_valid
    token = create(:api_token)
    token.update_column(:name, "x" * 101)
    token.revoke!
    expect(token.reload).to be_revoked
  end

  describe ".generate" do
    it "returns the record and a prefixed plaintext matching the stored SHA-256 digest" do
      user = create(:user)
      token, plaintext = described_class.generate(user: user, name: "CLI")

      expect(plaintext).to match(/\Asnugread_[1-9A-HJ-NP-Za-km-z]{32}\z/)
      expect(token).to be_persisted
      expect(token.token_digest).to eq(OpenSSL::Digest::SHA256.hexdigest(plaintext))
      expect(token.attributes.values).not_to include(plaintext)
    end

    it "allows duplicate names" do
      user = create(:user)
      2.times { described_class.generate(user: user, name: "CLI") }
      expect(user.api_tokens.count).to eq(2)
    end
  end

  describe ".authenticate" do
    let(:user) { create(:user) }
    let!(:pair) { described_class.generate(user: user, name: "CLI") }

    it "finds an active token" do
      expect(described_class.authenticate(pair.last)).to eq(pair.first)
    end

    it "ignores unknown, blank, revoked tokens and disabled users" do
      expect(described_class.authenticate("nope")).to be_nil
      expect(described_class.authenticate(nil)).to be_nil
      user.update!(disabled_at: Time.current)
      expect(described_class.authenticate(pair.last)).to be_nil
      user.enable!
      pair.first.revoke!
      expect(described_class.authenticate(pair.last)).to be_nil
    end
  end

  describe ".active" do
    it "excludes revoked tokens" do
      active = create(:api_token)
      create(:api_token, revoked_at: Time.current)
      expect(described_class.active).to contain_exactly(active)
    end
  end

  describe "#touch_last_used" do
    it "writes at most once per minute" do
      token = create(:api_token)
      freeze_time do
        token.touch_last_used
        expect(token.reload.last_used_at).to eq(Time.current)
        travel 30.seconds
        token.touch_last_used
        expect(token.reload.last_used_at).to eq(30.seconds.ago)
        travel 31.seconds
        token.touch_last_used
        expect(token.reload.last_used_at).to eq(Time.current)
      end
    end
  end

  it "is destroyed with its user" do
    token = create(:api_token)
    expect { token.user.destroy }.to change(described_class, :count).by(-1)
  end
end
