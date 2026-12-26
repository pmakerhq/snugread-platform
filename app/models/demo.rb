# A public demo instance (SNUGREAD_DEMO=true): each visitor gets an account of their own, deleted a day later. Visitors
# do not know each other, so they share nothing, and only admins add files. docs/decisions/0013-demo-mode.md.
module Demo
  LIFETIME = 24.hours
  # At a time, whatever the number of addresses they come from. With LimitedInDemo, it bounds the size of the database.
  MAX_ACCOUNTS = 500

  Full = Class.new(StandardError)

  def self.enabled? = ENV["SNUGREAD_DEMO"] == "true"

  # Nobody knows the password: the account is only reached by the session or the token that comes with it.
  def self.start!
    raise Full if User.where.not(expires_at: nil).count >= MAX_ACCOUNTS

    User.create!(email_address: "demo-#{SecureRandom.hex(8)}@demo.invalid", password: SecureRandom.base58(32),
                 onboarded_at: Time.current, expires_at: LIFETIME.from_now)
  end

  # Also when the mode was turned off since. An account that cannot be deleted does not keep the others.
  def self.purge!
    User.where(expires_at: ..Time.current).find_each do |user|
      user.destroy!
    rescue ActiveRecord::ActiveRecordError => error
      Rails.error.report(error, handled: true, context: { user_id: user.id })
    end
  end

  # Who counts as one visitor: an IPv6 network, since a single device can use any of its addresses.
  def self.visitor(address)
    ip = IPAddr.new(address)
    ip.ipv6? && !ip.ipv4_mapped? ? ip.mask(64).to_s : ip.to_s
  end
end
