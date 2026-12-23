require "rails_helper"

RSpec.describe ReadingAssistant do
  let(:book) { create(:book) }

  def call = described_class.call(book:, system: "Sum up.", text: "Once", schema: { type: "object" })

  it "sends nothing while no feature uses it" do
    use_ai_backend(:ollama)
    Setting.instance.update_columns(reading_assistant: true)

    expect(described_class.available?).to be(described_class::USES.any?)
    stub_const("ReadingAssistant::USES", [])
    expect(call).to be_nil
  end

  context "with a feature that uses it" do
    before { stub_const("ReadingAssistant::USES", %i[ recap ]) }

    it "sends nothing until the admin turns it on, AI identification or not" do
      use_ai_backend(:claude, enabled: true)
      expect(Setting).to be_ai_identification
      expect(call).to be_nil
    end

    it "asks the local model once turned on" do
      use_ai_backend(:ollama, enabled: false)
      stub_ollama({ "summary" => "Short" })
      Setting.instance.update!(reading_assistant: true)

      expect(call).to eq("summary" => "Short")
    end

    it "sends nothing to Claude without the separate confirmation, even when a key replaces a local model" do
      use_ai_backend(:ollama, enabled: false)
      Setting.instance.update!(reading_assistant: true)
      use_ai_backend(:claude, enabled: false)
      expect(call).to be_nil

      stub_claude({ "summary" => "Short" })
      Setting.instance.update!(reading_assistant_cloud: true)
      expect(call).to eq("summary" => "Short")
    end
  end
end
