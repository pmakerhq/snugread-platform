require "anthropic"

module AiIdentification
  # Claude Haiku through the official SDK, structured output constrained to AiIdentification::SCHEMA.
  # The key comes from ANTHROPIC_API_KEY only. No SDK retries: the enrichment cooldown decides when
  # to ask again.
  class Claude
    MODEL = "claude-haiku-5-5".freeze
    SOURCE = "anthropic".freeze
    MAX_TOKENS = 2048

    # Parsed JSON, or nil (refusal, cut-off answer, request rejected).
    def call(request)
      message = client.messages.create(
        model: MODEL,
        max_tokens: MAX_TOKENS,
        output_config: { effort: "low", format: { type: "json_schema", schema: SCHEMA } },
        system_: PROMPT,
        messages: [ { role: "user", content: [ *request.images.map { image(_1) }, { type: "text", text: request.text } ] } ]
      )
      AiIdentification.log(request.book, SOURCE, images: request.images.size, input_tokens: message.usage.input_tokens,
                         output_tokens: message.usage.output_tokens, outcome: "stop_reason=#{message.stop_reason}")
      return unless message.stop_reason == :end_turn

      AiIdentification.parse(message.content.find { _1.type == :text }&.text)
    rescue Anthropic::Errors::RateLimitError => e
      raise Enrichment::RateLimited.new(retry_after: Integer(e.headers&.fetch("retry-after", nil).to_s, exception: false))
    rescue Anthropic::Errors::APIConnectionError, Anthropic::Errors::InternalServerError => e
      raise Enrichment::TemporaryError, e.class.name
    rescue Anthropic::Errors::APIStatusError => e
      Rails.logger.warn("[AiIdentification] book #{request.book.id} via #{SOURCE}: HTTP #{e.status}")
      nil
    end

    private

    def client = Anthropic::Client.new(api_key: ENV.fetch("ANTHROPIC_API_KEY"), max_retries: 0, timeout: TIMEOUT)

    def image(jpeg) = { type: "image", source: { type: "base64", media_type: "image/jpeg", data: Base64.strict_encode64(jpeg) } }
  end
end
