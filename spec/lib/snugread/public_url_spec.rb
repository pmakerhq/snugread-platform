require "rails_helper"

RSpec.describe Snugread::PublicUrl do
  def from_env(env) = described_class.from_env(env)

  describe ".from_env" do
    it "is nil when nothing is configured" do
      expect(from_env({})).to be_nil
    end

    it "reads SNUGREAD_URL as an enforced origin" do
      url = from_env("SNUGREAD_URL" => "https://books.example.com/")
      expect(url).to be_enforced
      expect(url).to be_https
      expect(url.to_s).to eq("https://books.example.com")
      expect(url.url_options).to eq(protocol: "https", host: "books.example.com")
    end

    it "keeps a non-default port" do
      url = from_env("SNUGREAD_URL" => "http://192.168.1.10:8080")
      expect(url.to_s).to eq("http://192.168.1.10:8080")
      expect(url.url_options).to eq(protocol: "http", host: "192.168.1.10", port: 8080)
    end

    it "falls back to the deprecated SNUGREAD_HOST, https by default, for links only" do
      url = from_env("SNUGREAD_HOST" => "books.example.com")
      expect(url).not_to be_enforced
      expect(url.to_s).to eq("https://books.example.com")
      expect(from_env("SNUGREAD_HOST" => "nas:3000", "SNUGREAD_PROTOCOL" => "http").to_s).to eq("http://nas:3000")
    end

    it "prefers SNUGREAD_URL over SNUGREAD_HOST" do
      expect(from_env("SNUGREAD_URL" => "https://a.example.com", "SNUGREAD_HOST" => "b.example.com").host).to eq("a.example.com")
    end

    it "refuses anything but an origin, naming the variable" do
      [ "books.example.com", "ftp://books.example.com", "https://books.example.com/library", "https://user@books.example.com",
        "https://books.example.com/?a=1", "https://" ].each do |value|
        expect { from_env("SNUGREAD_URL" => value) }.to raise_error(ArgumentError, /SNUGREAD_URL must be .*#{Regexp.escape(value)}/)
      end
      expect { from_env("SNUGREAD_HOST" => "books.example.com/path") }.to raise_error(ArgumentError, /SNUGREAD_HOST/)
    end
  end

  it "builds the default sender and the allowed hosts" do
    url = from_env("SNUGREAD_URL" => "https://books.example.com")
    expect(url.mail_from).to eq("SnugRead <noreply@books.example.com>")
    expect(url.allowed_hosts("reader.example.com, 10.0.0.2")).to eq(%w[ books.example.com localhost 127.0.0.1 reader.example.com 10.0.0.2 ])
  end

  describe "#apply_to" do
    def config_for(env)
      config = ActiveSupport::OrderedOptions.new
      config.action_mailer = ActiveSupport::OrderedOptions.new
      config.action_cable = ActiveSupport::OrderedOptions.new
      from_env(env).apply_to(config)
      config
    end

    # The same middleware Rails builds from these settings, in the same order.
    def get(config, url) = stack(config).get(url, "HTTP_HOST" => URI(url).authority)

    def stack(config)
      app = ->(_env) { [ 200, { "set-cookie" => "session=1; path=/" }, [ "ok" ] ] }
      app = ActionDispatch::HostAuthorization.new(app, config.hosts, **config.host_authorization)
      app = ActionDispatch::SSL.new(app, **config.ssl_options) if config.force_ssl
      app = ActionDispatch::AssumeSSL.new(app) if config.assume_ssl
      Rack::MockRequest.new(app)
    end

    it "only sets links for the deprecated SNUGREAD_HOST" do
      config = config_for("SNUGREAD_HOST" => "books.example.com")
      expect(config.action_mailer.default_url_options).to eq(protocol: "https", host: "books.example.com")
      expect(config.hosts).to be_nil
      expect(config.force_ssl).to be_nil
    end

    context "with an https SNUGREAD_URL" do
      let(:config) { config_for("SNUGREAD_URL" => "https://books.example.test") }

      it "locks links, hosts, HTTPS and cable origins to it" do
        expect(config.action_mailer.default_url_options).to eq(protocol: "https", host: "books.example.test")
        expect(config.action_cable.allowed_request_origins).to eq([ "https://books.example.test" ])
        expect(config).to have_attributes(assume_ssl: true, force_ssl: true)
      end

      it "serves the configured host over HTTPS with HSTS and secure cookies" do
        response = get(config, "http://books.example.test/books")
        expect(response.status).to eq(200)
        expect(response.headers["strict-transport-security"]).to be_present
        expect(Array(response.headers["set-cookie"]).join).to include("secure")
      end

      it "refuses other hosts but keeps the healthcheck and localhost open" do
        expect(get(config, "http://evil.example/books").status).to eq(403)
        expect(get(config, "http://evil.example/up").status).to eq(200)
        expect(get(config, "http://localhost/up").status).to eq(200)
        expect(get(config, "http://127.0.0.1/books").status).to eq(200)
      end

      it "redirects plain HTTP to HTTPS except the healthcheck when SSL is not assumed" do
        config.assume_ssl = false
        expect(get(config, "http://books.example.test/books").status).to eq(301)
        expect(get(config, "http://localhost/up").status).to eq(200)
      end
    end

    it "does not force SSL for an http SNUGREAD_URL" do
      config = config_for("SNUGREAD_URL" => "http://nas.local:3000")
      expect(config.hosts).to include("nas.local")
      expect(config.force_ssl).to be_nil
      expect(get(config, "http://nas.local:3000/books").status).to eq(200)
    end
  end
end
