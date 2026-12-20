# AI identification backends stubbed with WebMock: hand-written responses, nothing sent anywhere.
module AiIdentificationStubs
  ANTHROPIC_URL = "https://api.anthropic.com/v1/messages".freeze
  OLLAMA_URL = "http://ollama.example.com:11434/api/chat".freeze

  def ai_answer(**overrides)
    { "title" => "Le Tour de Gaule", "authors" => [ "René Goscinny", "Albert Uderzo" ], "series" => "Astérix", "series_position" => 5,
      "language" => "fr", "isbn" => nil, "publisher" => "Dargaud", "confidence" => "high",
      "read_on_pages" => %w[ title authors series series_position ] }.merge(overrides.stringify_keys)
  end

  # backend: :claude (ANTHROPIC_API_KEY) or :ollama (OLLAMA_URL), with AI identification switched on.
  def use_ai_backend(backend, enabled: true)
    # The SDK also reads ANTHROPIC_BASE_URL, ANTHROPIC_AUTH_TOKEN...: none of the developer's may leak in.
    env = ENV.to_h.reject { |key, _| key.start_with?("ANTHROPIC_", "OLLAMA_") }
    env["ANTHROPIC_API_KEY"] = "sk-test" if backend == :claude
    env["OLLAMA_URL"] = "http://ollama.example.com:11434" if backend == :ollama
    stub_const("ENV", env)
    Setting.instance.update!(ai_identification: enabled) if backend
  end

  def stub_claude(answer = ai_answer, stop_reason: "end_turn", text: answer.to_json, status: 200, headers: {})
    body = status == 429 ? { type: "error", error: { type: "rate_limit_error", message: "slow down" } }.to_json : claude_body(answer, stop_reason:, text:)
    stub_request(:post, ANTHROPIC_URL).to_return(status:, body:, headers: { "Content-Type" => "application/json" }.merge(headers))
  end

  # A Messages API reply carrying the answer as JSON text.
  def claude_body(answer, stop_reason: "end_turn", text: answer.to_json)
    { id: "msg_test", type: "message", role: "assistant", model: "claude-haiku-5-5", stop_reason:, stop_sequence: nil,
      content: [ { type: "text", text: } ], usage: { input_tokens: 4200, output_tokens: 90 } }.to_json
  end

  def stub_ollama(answer = ai_answer, status: 200, done_reason: "stop")
    body = { model: "gemma3", message: { role: "assistant", content: answer.to_json }, done: true, done_reason:,
             prompt_eval_count: 1800, eval_count: 80 }
    stub_request(:post, OLLAMA_URL).to_return(status:, body: (status == 200 ? body.to_json : %({"error":"model not found"})),
                                              headers: { "Content-Type" => "application/json" })
  end
end

RSpec.configure { |config| config.include AiIdentificationStubs }
