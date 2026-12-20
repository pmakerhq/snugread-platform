require "active_support/core_ext/integer/time"

Rails.application.configure do
  # Settings specified here will take precedence over those in config/application.rb.

  # Code is not reloaded between requests.
  config.enable_reloading = false

  # Eager load code on boot for better performance and memory savings (ignored by Rake tasks).
  config.eager_load = true

  # Full error reports are disabled.
  config.consider_all_requests_local = false

  # Turn on fragment caching in view templates.
  config.action_controller.perform_caching = true

  # Cache assets for far-future expiry since they are all digest stamped.
  config.public_file_server.headers = { "cache-control" => "public, max-age=#{1.year.to_i}" }

  # Enable serving of images, stylesheets, and JavaScripts from an asset server.
  # config.asset_host = "http://assets.example.com"

  # Store uploaded files on the local file system (see config/storage.yml for options).
  config.active_storage.service = :images

  # Thruster serves book downloads from disk when the app answers with X-Sendfile.
  config.action_dispatch.x_sendfile_header = "X-Sendfile"

  # Log to STDOUT with the current request id as a default log tag.
  config.log_tags = [ :request_id ]
  config.logger   = ActiveSupport::TaggedLogging.logger(STDOUT)

  # Change to "debug" to log everything (including potentially personally-identifiable information!).
  config.log_level = ENV.fetch("RAILS_LOG_LEVEL", "info")

  # Prevent health checks from clogging up the logs.
  config.silence_healthcheck_path = "/up"

  # Don't log any deprecations.
  config.active_support.report_deprecations = false

  # Replace the default in-process memory cache store with a durable alternative.
  config.cache_store = :solid_cache_store

  # Replace the default in-process and non-durable queuing backend for Active Job.
  config.active_job.queue_adapter = :solid_queue
  config.solid_queue.connects_to = { database: { writing: :queue } }

  # Public address (SNUGREAD_URL, or the deprecated SNUGREAD_HOST): links in emails and jobs, and with
  # SNUGREAD_URL also allowed hosts, HTTPS and Action Cable origins. Unset, any host is served over plain HTTP.
  public_url = Snugread::PublicUrl.current = Snugread::PublicUrl.from_env
  if public_url
    public_url.apply_to(config)
    warn "SNUGREAD_HOST is deprecated, set SNUGREAD_URL=#{public_url} instead." unless public_url.enforced?
    Rails.application.routes.default_url_options = public_url.url_options
  else
    config.action_mailer.default_url_options = { host: "localhost", protocol: "https" }
  end

  # Outgoing email is optional and configured through environment variables only.
  # Links in emails need the public address, so SMTP without it is a boot error.
  if ENV["SMTP_ADDRESS"].present?
    if public_url.nil?
      raise "SNUGREAD_URL is required when SMTP_ADDRESS is set: links in emails would point to the wrong place."
    end

    config.action_mailer.raise_delivery_errors = true
    config.action_mailer.smtp_settings = {
      address: ENV["SMTP_ADDRESS"],
      port: (ENV["SMTP_PORT"].presence || 587).to_i,
      user_name: ENV["SMTP_USERNAME"].presence,
      password: ENV["SMTP_PASSWORD"].presence,
      authentication: (ENV["SMTP_AUTHENTICATION"].presence || "plain").to_sym,
      enable_starttls_auto: (ENV["SMTP_ENABLE_STARTTLS"].presence || "true") == "true"
    }
  end

  # Enable locale fallbacks for I18n (makes lookups for any locale fall back to
  # the I18n.default_locale when a translation cannot be found).
  config.i18n.fallbacks = true

  # Do not dump schema after migrations.
  config.active_record.dump_schema_after_migration = false

  # Only use :id for inspections in production.
  config.active_record.attributes_for_inspect = [ :id ]
end
