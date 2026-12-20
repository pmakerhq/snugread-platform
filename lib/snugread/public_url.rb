require "uri"

module Snugread
  # The address people use to reach this instance, from the environment:
  # - SNUGREAD_URL, a full origin such as https://books.example.com (scheme, host, optional port). It is
  #   authoritative: links, allowed hosts, HTTPS and Action Cable origins all follow it.
  # - SNUGREAD_HOST (+ SNUGREAD_PROTOCOL, default https), deprecated: only used to build links, nothing
  #   is enforced, so instances already configured that way keep answering on any host.
  # Loaded from config/application.rb (not autoloaded): production.rb needs it before Zeitwerk is set up.
  class PublicUrl
    LOCAL_HOSTS = %w[ localhost 127.0.0.1 ].freeze

    # The instance's address, set by config/environments/production.rb (nil when unconfigured).
    class << self
      attr_accessor :current
    end

    attr_reader :uri

    def self.from_env(env = ENV)
      if (url = env["SNUGREAD_URL"].presence)
        new(parse(url), enforced: true)
      elsif (host = env["SNUGREAD_HOST"].presence)
        new(parse("#{env["SNUGREAD_PROTOCOL"].presence || "https"}://#{host}", variable: "SNUGREAD_HOST"), enforced: false)
      end
    end

    def self.parse(value, variable: "SNUGREAD_URL")
      uri = URI.parse(value.strip)
      valid = uri.is_a?(URI::HTTP) && uri.host.present? && uri.userinfo.nil? &&
        uri.path.in?([ "", "/" ]) && uri.query.nil? && uri.fragment.nil?
      raise URI::InvalidURIError unless valid
      uri
    rescue URI::InvalidURIError
      raise ArgumentError, "#{variable} must be the public address of SnugRead, such as https://books.example.com " \
        "(scheme, host and optional port, no path), got #{value.inspect}."
    end

    def initialize(uri, enforced:)
      @uri = uri
      @enforced = enforced
    end

    # Whether hosts, HTTPS and cable origins are locked to this URL (SNUGREAD_URL), or only links (SNUGREAD_HOST).
    def enforced? = @enforced

    def host = uri.host

    def https? = uri.scheme == "https"

    def to_s = "#{uri.scheme}://#{uri.host}#{":#{uri.port}" unless uri.port == uri.default_port}"

    def url_options
      { protocol: uri.scheme, host: uri.host, port: (uri.port unless uri.port == uri.default_port) }.compact
    end

    def mail_from = "SnugRead <noreply@#{host}>"

    # Hosts allowed by host authorization; localhost stays allowed for the container healthcheck.
    def allowed_hosts(extra = ENV["SNUGREAD_EXTRA_HOSTS"])
      [ host, *LOCAL_HOSTS, *extra.to_s.split(/[\s,]+/).compact_blank ].uniq
    end

    def apply_to(config)
      config.action_mailer.default_url_options = url_options
      return unless enforced?

      health_check = ->(request) { request.path == "/up" }
      config.hosts = allowed_hosts
      config.host_authorization = { exclude: health_check }
      config.action_cable.allowed_request_origins = [ to_s ]
      return unless https?

      config.assume_ssl = true
      config.force_ssl = true
      config.ssl_options = { redirect: { exclude: health_check } }
    end
  end
end
