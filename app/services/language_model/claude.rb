require "anthropic"

module LanguageModel
  # Claude Haiku through the official SDK, structured output constrained to the schema of the question.
  # The key comes from ANTHROPIC_API_KEY only. No SDK retries: the caller decides when to ask again.
  class Claude
    MODEL = "claude-haiku-5-5".freeze
    SOURCE = "anthropic".freeze

    # Parsed JSON, or nil (refusal, cut-off answer, request rejected).
    def call(question)
      message = client.messages.create(
        model: MODEL,
        max_tokens: question.max_tokens,
        output_config: { effort: "low", format: { type: "json_schema", schema: question.schema } },
        system_: question.system,
        messages: [ { role: "user", content: [ *question.images.map { image(_1) }, { type: "text", text: question.text } ] } ]
      )
      LanguageModel.log(question, SOURCE, input_tokens: message.usage.input_tokens, output_tokens: message.usage.output_tokens,
                        outcome: "stop_reason=#{message.stop_reason}")
      return unless message.stop_reason == :end_turn

      LanguageModel.parse(message.content.find { _1.type == :text }&.text)
    rescue Anthropic::Errors::RateLimitError => e
      raise Enrichment::RateLimited.new(retry_after: Integer(e.headers&.fetch("retry-after", nil).to_s, exception: false))
    rescue Anthropic::Errors::APIConnectionError, Anthropic::Errors::InternalServerError => e
      raise Enrichment::TemporaryError, e.class.name
    rescue Anthropic::Errors::APIStatusError => e
      Rails.logger.warn("#{question.label} via #{SOURCE}: HTTP #{e.status}")
      nil
    end

    private

    def client = Anthropic::Client.new(api_key: ENV.fetch("ANTHROPIC_API_KEY"), max_retries: 0, timeout: TIMEOUT)

    def image(jpeg) = { type: "image", source: { type: "base64", media_type: "image/jpeg", data: Base64.strict_encode64(jpeg) } }
  end
end
