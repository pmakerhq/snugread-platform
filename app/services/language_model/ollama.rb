require "net/http"

module LanguageModel
  # A model served by Ollama (https://ollama.com) on your own network: nothing leaves it.
  # Native /api/chat with base64 `images` and `format` set to the schema of the question. AI identification
  # needs a model that reads images (gemma3, qwen2.5vl, llama3.2-vision...).
  class Ollama
    SOURCE = "ollama".freeze
    DEFAULT_MODEL = "gemma3".freeze
    # Ollama drops, without a word, the start of a prompt longer than its context (4,096 tokens by default).
    # Contexts double from there: each new size reloads the model.
    CONTEXT = 4096
    CHARS_PER_TOKEN = 3

    def self.model = ENV["OLLAMA_MODEL"].presence || DEFAULT_MODEL

    # Parsed JSON, or nil (unknown model, bad request).
    def call(question)
      response = post(
        model: self.class.model, stream: false, format: question.schema, options: options(question),
        messages: [ { role: "system", content: question.system },
                    { role: "user", content: question.text, images: question.images.map { Base64.strict_encode64(_1) } } ]
      )
      case response
      when Net::HTTPSuccess
        body = LanguageModel.parse(response.body) || {}
        LanguageModel.log(question, SOURCE, input_tokens: body["prompt_eval_count"], output_tokens: body["eval_count"],
                          outcome: "done_reason=#{body['done_reason']}")
        LanguageModel.parse(body.dig("message", "content")) if body["done_reason"].in?([ nil, "stop" ])
      when Net::HTTPTooManyRequests then raise Enrichment::RateLimited
      when Net::HTTPServerError then raise Enrichment::TemporaryError, "HTTP #{response.code}"
      else
        Rails.logger.warn("#{question.label} via #{SOURCE}: HTTP #{response.code}")
        nil
      end
    rescue *Enrichment::Http::NETWORK_ERRORS => e
      raise Enrichment::TemporaryError, e.class.name
    end

    private

    def options(question)
      tokens = ((question.system.length + question.text.length) / CHARS_PER_TOKEN) + question.max_tokens
      context = CONTEXT
      context *= 2 while context < tokens
      { temperature: 0, **({ num_ctx: context } if context > CONTEXT) }
    end

    def post(payload)
      uri = URI.join(ENV.fetch("OLLAMA_URL"), "/api/chat")
      Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", open_timeout: 10, read_timeout: TIMEOUT) do |http|
        http.post(uri.path, payload.to_json, "Content-Type" => "application/json")
      end
    end
  end
end
