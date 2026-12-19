module Snugread
  # Every email-based feature (magic link, forgot password, invitation emails) is hidden
  # unless this is true. Development and test always deliver (to the log / test mailbox).
  def self.mail_configured?
    !Rails.env.production? || ENV["SMTP_ADDRESS"].present?
  end
end
