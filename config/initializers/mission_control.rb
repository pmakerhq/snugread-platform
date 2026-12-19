# Mission Control Jobs dashboard (/jobs) is protected by HTTP basic auth.
# Without both variables set, access is denied.
Rails.application.configure do
  config.mission_control.jobs.http_basic_auth_user = ENV["MISSION_CONTROL_USER"]
  config.mission_control.jobs.http_basic_auth_password = ENV["MISSION_CONTROL_PASSWORD"]
end
