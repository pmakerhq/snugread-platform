class ApplicationMailer < ActionMailer::Base
  default from: -> { ENV["MAILER_FROM"].presence || Snugread::PublicUrl.current&.mail_from || "SnugRead <noreply@example.com>" }
  layout "mailer"
end
