require "net/http"

module Audiobooks
  # A speech-to-text server that speaks the OpenAI protocol (POST /v1/audio/transcriptions), whisper.cpp and faster-whisper
  # servers included. SNUGREAD_TRANSCRIBE_URL is its address, with or without /v1; SNUGREAD_TRANSCRIBE_MODEL and
  # SNUGREAD_TRANSCRIBE_KEY are optional. It gets the audio, never the text of the book, and only once the admin
  # allowed that server (Setting.transcription?).
  module Transcriber
    DEFAULT_MODEL = "whisper-1".freeze
    # A small server without a graphics card may need longer than the audio lasts.
    TIMEOUT = 15.minutes.to_i

    # The server is down, busy or too slow: worth another try. Refused: it will not answer better later.
    class Unavailable < StandardError; end
    class Refused < StandardError; end

    module_function

    def url
      base = ENV["SNUGREAD_TRANSCRIBE_URL"].presence or return
      uri = URI.parse(base.strip.chomp("/"))
      return unless uri.is_a?(URI::HTTP) && uri.host.present?

      uri.path = "#{uri.path.delete_suffix("/v1")}/v1/audio/transcriptions"
      uri
    rescue URI::InvalidURIError
      nil
    end

    def available? = url.present?
    def host = url&.then { [ _1.host, (_1.port unless _1.port == _1.default_port) ].compact.join(":") }

    # [ { "start", "end", "text" } ] in seconds from the start of the file.
    def call(path, language: nil)
      response = File.open(path, "rb") { |file| post(file, language) }
      case response
      when Net::HTTPSuccess
        segments = JSON.parse(response.body)["segments"]
        raise Refused, "no segments with times" unless segments.is_a?(Array)

        segments.select { _1.is_a?(Hash) }.map { _1.slice("start", "end", "text") }
      when Net::HTTPTooManyRequests, Net::HTTPServerError then raise Unavailable, "HTTP #{response.code}"
      else raise Refused, "HTTP #{response.code}"
      end
    rescue JSON::ParserError, TypeError
      raise Refused, "not JSON"
    rescue *Enrichment::Http::NETWORK_ERRORS => e
      raise Unavailable, e.class.name
    end

    def post(file, language)
      uri = url
      request = Net::HTTP::Post.new(uri)
      request["Authorization"] = "Bearer #{ENV["SNUGREAD_TRANSCRIBE_KEY"]}" if ENV["SNUGREAD_TRANSCRIBE_KEY"].present?
      fields = [ [ "model", ENV["SNUGREAD_TRANSCRIBE_MODEL"].presence || DEFAULT_MODEL ], [ "response_format", "verbose_json" ],
                 [ "timestamp_granularities[]", "segment" ], ([ "language", language ] if language.present?) ].compact
      # A plain name: the one on disk says what the book is.
      request.set_form([ *fields, [ "file", file, { filename: "audio#{File.extname(file.path)}" } ] ], "multipart/form-data")
      Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", open_timeout: 10, read_timeout: TIMEOUT, write_timeout: 60) { _1.request(request) }
    end
  end
end
