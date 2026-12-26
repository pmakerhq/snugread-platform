require "rails_helper"

# == Schema Information
#
# Table name: users
#
#  id                     :integer          not null, primary key
#  disabled_at            :datetime
#  email_address          :string           not null
#  expires_at             :datetime
#  highlights_returned_on :date
#  locale                 :string
#  magic_link_consumed_at :datetime
#  name                   :string(40)
#  onboarded_at           :datetime
#  password_digest        :string           not null
#  reader_settings        :json             not null
#  role                   :string           default("member"), not null
#  created_at             :datetime         not null
#  updated_at             :datetime         not null
#
# Indexes
#
#  index_users_on_email_address  (email_address) UNIQUE
#
RSpec.describe User do
  subject(:user) { build(:user) }

  describe "reader settings" do
    it "defaults to publisher font, 100%, system theme and normal margins" do
      expect(user.reader_settings_with_defaults).to eq("font" => "publisher", "font_size" => 100, "theme" => "system", "margins" => "normal")
    end

    it "merges stored values over the defaults" do
      user.assign_attributes(theme: "dark", font_size: "140")
      expect(user.reader_settings_with_defaults).to include("theme" => "dark", "font_size" => 140, "font" => "publisher")
    end

    it "validates each setting" do
      { font: "comic", font_size: 79, theme: "neon", margins: "huge" }.each do |key, value|
        user.public_send("#{key}=", value)
        expect(user).not_to be_valid
        expect(user.errors).to include(key)
        user.public_send("#{key}=", nil)
      end
    end

    it "rejects a non-numeric or out-of-range size" do
      [ "999", "abc", "12.5", 100.5 ].each do |value|
        user.font_size = value
        expect(user).not_to be_valid
      end
      user.font_size = "200"
      expect(user).to be_valid
    end

    it "drops unknown keys" do
      user.reader_settings = { "theme" => "dark", "line_height" => 2 }
      user.valid?
      expect(user.reader_settings).to eq("theme" => "dark")
    end
  end

  describe "validations" do
    it { is_expected.to be_valid }
    it { is_expected.to validate_presence_of(:email_address) }
    it { is_expected.to validate_uniqueness_of(:email_address).case_insensitive }
    it { is_expected.to validate_length_of(:password).is_at_least(8) }
    it { is_expected.to define_enum_for(:role).with_values(admin: "admin", member: "member").backed_by_column_of_type(:string) }

    it "rejects a malformed email address" do
      user.email_address = "not-an-email"
      expect(user).not_to be_valid
    end

    it "validates the role" do
      expect { user.role = "root" }.not_to raise_error
      expect(user).not_to be_valid
    end
  end

  it "normalizes the email address" do
    expect(described_class.new(email_address: "  Alice@Example.COM ").email_address).to eq("alice@example.com")
  end

  it "treats email addresses case insensitively" do
    create(:user, email_address: "bob@example.com")
    expect(build(:user, email_address: "BOB@example.com")).not_to be_valid
  end

  describe "scopes" do
    it "separates active users and admins" do
      admin = create(:user, :admin)
      disabled = create(:user, :disabled)
      expect(described_class.active).to include(admin)
      expect(described_class.active).not_to include(disabled)
      expect(described_class.admins).to contain_exactly(admin)
    end
  end

  describe ".create_first_admin!" do
    let(:attributes) { { email_address: "root@example.com", password: "correct horse battery", password_confirmation: "correct horse battery" } }

    it "creates an admin on an empty table" do
      expect(described_class.create_first_admin!(attributes)).to be_admin
    end

    it "refuses once a user exists" do
      create(:user)
      expect { described_class.create_first_admin!(attributes) }.to raise_error(User::AlreadySetUp)
    end
  end

  describe "magic link token" do
    let(:user) { create(:user) }

    it "resolves to the user until consumed" do
      token = user.generate_token_for(:magic_link)
      found = described_class.find_by_magic_link_token(token)
      expect(found).to eq(user)
      expect(found.consume_magic_link).to be(true)
      expect(described_class.find_by_magic_link_token(token)).to be_nil
    end

    it "can be consumed only once" do
      stale = described_class.find(user.id)
      expect(user.consume_magic_link).to be(true)
      expect(stale.consume_magic_link).to be(false)
    end

    it "expires after 15 minutes" do
      token = user.generate_token_for(:magic_link)
      travel 14.minutes
      expect(described_class.find_by_magic_link_token(token)).to eq(user)
      travel 2.minutes
      expect(described_class.find_by_magic_link_token(token)).to be_nil
    end
  end

  describe ".invite" do
    it "creates a user with an unusable random password" do
      invited = described_class.invite(email_address: "new@example.com", role: "member")
      expect(invited).to be_persisted
      expect(invited.password_digest).to be_present
      expect(invited).to be_member
    end
  end

  describe "invitation token" do
    let(:invited) { described_class.invite(email_address: "new@example.com", role: "member") }
    let(:token) { invited.generate_token_for(:invitation) }

    it "finds the user" do
      expect(described_class.find_by_invitation_token(token)).to eq(invited)
    end

    it "is single use" do
      token
      invited.update!(password: "a brand new password")
      expect(described_class.find_by_invitation_token(token)).to be_nil
    end

    it "expires after 7 days" do
      token
      travel 8.days do
        expect(described_class.find_by_invitation_token(token)).to be_nil
      end
    end

    it "is rejected for a disabled user" do
      invited.disable!
      expect(described_class.find_by_invitation_token(token)).to be_nil
    end
  end

  describe "last active admin guard" do
    let!(:admin) { create(:user, :admin) }

    it "blocks demoting the last admin" do
      expect(admin.update(role: :member)).to be(false)
      expect(admin.errors[:base]).to be_present
    end

    it "blocks disabling the last admin" do
      expect { admin.disable! }.to raise_error(ActiveRecord::RecordInvalid)
    end

    it "gives the reason when an admin tries to disable the last admin or themselves" do
      other = create(:user, :admin)
      expect(other.disable(by: other)).to be(false)
      expect(other.errors).to be_of_kind(:base, :own_account)

      other.update_columns(role: "member") # demoted while their request was running
      expect(admin.disable(by: other)).to be(false)
      expect(admin.errors).to be_of_kind(:base, :last_admin)
      expect(admin.reload).to be_active
    end

    it "allows it when another active admin exists" do
      create(:user, :admin)
      expect(admin.update(role: :member)).to be(true)
    end

    it "does not count a disabled admin" do
      create(:user, :admin, :disabled)
      expect(admin.update(role: :member)).to be(false)
    end
  end

  describe "#disable!" do
    it "stamps disabled_at and destroys sessions" do
      create(:user, :admin)
      member = create(:user)
      create(:session, user: member)
      member.disable!
      expect(member).to be_disabled
      expect(member.sessions).to be_empty
    end
  end
end
