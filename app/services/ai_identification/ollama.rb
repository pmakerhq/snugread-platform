require "net/http"

module AiIdentification
  # A vision model served by Ollama (https://ollama.com) on your own network: nothing leaves it.
  # Native /api/chat with base64 `images` and `format` set to AiIdentification::SCHEMA. The model must
  # read images (gemma3, qwen2.5vl, llama3.2-vision...).
  class Ollama
    SOURCE = "ollama".freeze
    DEFAULT_MODEL = "gemma3".freeze

    def self.model = ENV["OLLAMA_MODEL"].presence || DEFAULT_MODEL

    # Parsed JSON, or nil (unknown model, bad request).
    def call(request)
      response = post(
        model: self.class.model, stream: false, format: SCHEMA, options: { temperature: 0 },
        messages: [ { role: "system", content: PROMPT },
                    { role: "user", content: request.text, images: request.images.map { Base64.strict_encode64(_1) } } ]
      )
      case response
      when Net::HTTPSuccess
        body = AiIdentification.parse(response.body) || {}
        AiIdentification.log(request.book, SOURCE, images: request.images.size, input_tokens: body["prompt_eval_count"],
                           output_tokens: body["eval_count"], outcome: "done_reason=#{body['done_reason']}")
        AiIdentification.parse(body.dig("message", "content")) if body["done_reason"].in?([ nil, "stop" ])
      when Net::HTTPTooManyRequests then raise Enrichment::RateLimited
      when Net::HTTPServerError then raise Enrichment::TemporaryError, "HTTP #{response.code}"
      else
        Rails.logger.warn("[AiIdentification] book #{request.book.id} via #{SOURCE}: HTTP #{response.code}")
        nil
      end
    rescue *Enrichment::Http::NETWORK_ERRORS => e
      raise Enrichment::TemporaryError, e.class.name
    end

    private

    def post(payload)
      uri = URI.join(ENV.fetch("OLLAMA_URL"), "/api/chat")
      Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", open_timeout: 10, read_timeout: TIMEOUT) do |http|
        http.post(uri.path, payload.to_json, "Content-Type" => "application/json")
      end
    end
  end
end
