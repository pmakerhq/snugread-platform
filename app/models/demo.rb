# A public demo instance (SNUGREAD_DEMO=true): each visitor gets an account of their own, deleted a day later. Visitors
# do not know each other, so they share nothing, and only admins add files. docs/decisions/0013-demo-mode.md.
module Demo
  LIFETIME = 24.hours

  def self.enabled? = ENV["SNUGREAD_DEMO"] == "true"

  # Nobody knows the password: the account is only reached by the session or the token that comes with it.
  def self.start!
    User.create!(email_address: "demo-#{SecureRandom.hex(8)}@demo.invalid", password: SecureRandom.base58(32),
                 onboarded_at: Time.current, expires_at: LIFETIME.from_now)
  end

  # Also when the mode was turned off since.
  def self.purge! = User.where(expires_at: ..Time.current).find_each(&:destroy!)
end
