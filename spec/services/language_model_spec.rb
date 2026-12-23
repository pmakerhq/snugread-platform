require "rails_helper"

RSpec.describe LanguageModel do
  let(:schema) { { type: "object", additionalProperties: false, required: %w[ summary ], properties: { summary: { type: "string" } } } }

  def ask(text: "Once upon a time", **) = described_class.ask(label: "[Test] book 1", system: "Sum up.", text:, schema:, **)

  it "prefers a local Ollama over Anthropic, and is nil without either" do
    use_ai_backend(nil)
    expect(described_class.backend).to be_nil
    expect(described_class).not_to be_available
    expect(ask).to be_nil

    use_ai_backend(:claude, enabled: false)
    expect(described_class.backend).to eq(LanguageModel::Claude)
    expect(described_class).to be_cloud

    stub_const("ENV", ENV.to_h.merge("OLLAMA_URL" => "http://ollama.example.com:11434"))
    expect(described_class.backend).to eq(LanguageModel::Ollama)
    expect(described_class).not_to be_cloud
  end

  it "sends text and schema to Claude and gives the parsed answer, logging token counts only" do
    use_ai_backend(:claude, enabled: false)
    stub_claude({ "summary" => "SECRET-ANSWER" })
    logged = []
    allow(Rails.logger).to receive(:info) { |message| logged << message }

    expect(ask(text: "SECRET-TEXT", max_tokens: 900)).to eq("summary" => "SECRET-ANSWER")
    expect(a_request(:post, AiIdentificationStubs::ANTHROPIC_URL).with { |request|
      json = JSON.parse(request.body)
      json["max_tokens"] == 900 && json["system"] == "Sum up." && json["messages"].first["content"] == [ { "type" => "text", "text" => "SECRET-TEXT" } ] &&
        json.dig("output_config", "format", "schema", "required") == [ "summary" ]
    }).to have_been_made
    expect(logged).to include(/\[Test\] book 1 via anthropic: 0 image\(s\), input_tokens=4200 output_tokens=90/)
    expect(logged.join).not_to include("SECRET")
  end

  it "gives nothing when Claude refuses, stops early or answers something else than JSON" do
    use_ai_backend(:claude, enabled: false)
    [ { stop_reason: "refusal" }, { stop_reason: "max_tokens" }, { text: "Sure!" } ].each do |reply|
      stub_claude(**reply)
      expect(ask).to be_nil
    end
  end

  it "gives Ollama a context that holds a long text, which it would cut without a word" do
    use_ai_backend(:ollama, enabled: false)
    stub_ollama({ "summary" => "Short" })

    expect(ask).to eq("summary" => "Short")
    ask(text: "a" * 60_000, max_tokens: 1000)

    contexts = WebMock::RequestRegistry.instance.requested_signatures.hash.keys.map { JSON.parse(_1.body).dig("options", "num_ctx") }
    expect(contexts).to eq([ nil, 32_768 ])
  end

  it "gives nothing when Ollama stops before the end" do
    use_ai_backend(:ollama, enabled: false)
    stub_ollama({ "summary" => "Cut" }, done_reason: "length")
    expect(ask).to be_nil
  end
end
