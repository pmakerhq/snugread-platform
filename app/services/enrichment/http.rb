require "net/http"

module Enrichment
  # The only outgoing HTTP of the app. Fixed host allowlist checked before every request and
  # every redirect (max 3, https only), 10 s timeouts, one request per provider every
  # Enrichment.min_interval seconds. Cover redirects of Open Library end on archive.org.
  module Http
    ALLOWED_HOSTS = %w[ openlibrary.org covers.openlibrary.org www.googleapis.com books.google.com archive.org catalogue.bnf.fr en.wiktionary.org fr.wiktionary.org ].freeze
    ALLOWED_SUFFIXES = %w[ .archive.org ].freeze
    MAX_REDIRECTS = 3
    # The app has no release number yet.
    VERSION = "0.1"
    TIMEOUT = 10
    NETWORK_ERRORS = [ Timeout::Error, SocketError, SystemCallError, OpenSSL::SSL::SSLError, EOFError, Net::ProtocolError, IOError ].freeze

    @mutex = Mutex.new
    @last_request = {}

    class << self
      def user_agent = "SnugRead/#{VERSION} (+https://snugread.com)"

      # Parsed JSON, or nil on 404 / other client errors / invalid JSON.
      def json(url, provider:)
        body = get(url, provider:, accept: "application/json")
        JSON.parse(body) if body
      rescue JSON::ParserError
        nil
      end

      # Response body as text (XML APIs), or nil on 404 / other client errors.
      def text(url, provider:)
        get(url, provider:, accept: "application/xml")&.force_encoding("UTF-8")&.scrub
      end

      # Raw bytes (nil when missing or larger than max_bytes).
      def binary(url, provider:, max_bytes:)
        get(url, provider:, accept: "image/*", max_bytes:)
      end

      def allowed?(uri)
        uri.is_a?(URI::HTTPS) && (ALLOWED_HOSTS.include?(uri.host) || ALLOWED_SUFFIXES.any? { uri.host.to_s.end_with?(_1) })
      end

      private
        def get(url, provider:, accept:, max_bytes: nil, redirects: 0)
          uri = URI.parse(url.to_s)
          raise BlockedHost, "host not allowed: #{uri.host}" unless allowed?(uri)

          throttle(provider)
          response, body = request(uri, accept, max_bytes)
          case response
          when Net::HTTPSuccess then body
          when Net::HTTPRedirection
            raise TemporaryError, "too many redirects" if redirects >= MAX_REDIRECTS

            get(URI.join(uri, response["location"]).to_s, provider:, accept:, max_bytes:, redirects: redirects + 1)
          when Net::HTTPTooManyRequests then raise RateLimited.new(retry_after: retry_after(response))
          when Net::HTTPServerError then raise TemporaryError, "HTTP #{response.code}"
          end
        rescue URI::InvalidURIError
          nil
        rescue *NETWORK_ERRORS => e
          raise TemporaryError, "#{e.class}: #{e.message}"
        end

        # [response, body]; a body over max_bytes stops the download and yields nil.
        def request(uri, accept, max_bytes)
          http = Net::HTTP.new(uri.host, uri.port)
          http.use_ssl = true
          http.open_timeout = http.read_timeout = TIMEOUT
          http.start do |connection|
            connection.request(Net::HTTP::Get.new(uri, "User-Agent" => user_agent, "Accept" => accept)) do |response|
              body = read_body(response, max_bytes) if response.is_a?(Net::HTTPSuccess)
              return [ response, body ]
            end
          end
        end

        def read_body(response, max_bytes)
          body = +""
          response.read_body do |chunk|
            body << chunk
            return nil if max_bytes && body.bytesize > max_bytes
          end
          body
        end

        def retry_after(response)
          value = response["retry-after"].to_s
          value.to_i if value.match?(/\A\d+\z/)
        end

        def throttle(provider)
          @mutex.synchronize do
            wait = @last_request[provider].to_f + Enrichment.min_interval - Process.clock_gettime(Process::CLOCK_MONOTONIC)
            sleep(wait) if wait.positive?
            @last_request[provider] = Process.clock_gettime(Process::CLOCK_MONOTONIC)
          end
        end
    end
  end
end
