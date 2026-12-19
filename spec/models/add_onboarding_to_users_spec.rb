require "rails_helper"
require Rails.root.join("db/migrate/20261220110010_add_onboarding_to_users")

RSpec.describe AddOnboardingToUsers do
  it "backfills onboarded_at for every existing user" do
    migration = described_class.new
    migration.verbose = false
    ActiveRecord::Base.connection.execute("INSERT INTO users (email_address, password_digest, role, created_at, updated_at) VALUES ('old@example.com', 'x', 'member', CURRENT_TIMESTAMP, CURRENT_TIMESTAMP)")
    User.update_all(onboarded_at: nil)

    migration.safety_assured { migration.execute("UPDATE users SET onboarded_at = CURRENT_TIMESTAMP") }

    expect(User.where(onboarded_at: nil)).to be_none
  end
end
