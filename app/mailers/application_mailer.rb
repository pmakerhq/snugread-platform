class ApplicationMailer < ActionMailer::Base
  default from: ENV["MAILER_FROM"].presence || "SnugRead <noreply@example.com>"
  layout "mailer"
end
