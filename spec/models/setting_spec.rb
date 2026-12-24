require "rails_helper"

# == Schema Information
#
# Table name: settings
#
#  id                      :integer          not null, primary key
#  ai_identification       :boolean          default(FALSE), not null
#  reading_assistant       :boolean          default(FALSE), not null
#  reading_assistant_cloud :boolean          default(FALSE), not null
#  server_identifier       :string(36)       not null
#  write_corrections       :boolean          default(TRUE), not null
#  created_at              :datetime         not null
#  updated_at              :datetime         not null
#
RSpec.describe Setting do
  it "writes corrections into files by default" do
    expect(described_class.instance.write_corrections).to be(true)
  end

  it "keeps one random server identifier" do
    identifier = described_class.instance.server_identifier

    expect(identifier).to match(/\A\h{8}-\h{4}-4\h{3}-[89ab]\h{3}-\h{12}\z/)
    expect(described_class.instance.server_identifier).to eq(identifier)
    expect(described_class.new.server_identifier).not_to eq(identifier)
  end

  it "uses the row that another process creates at the same time" do
    created = nil
    allow(described_class).to receive(:first) do
      created = described_class.create!
      nil
    end

    expect(described_class.instance).to eq(created)
    expect(described_class.count).to eq(1)
  end

  it "catches up on earlier corrections when writing is turned on, not on other changes" do
    setting = described_class.instance
    setting.update!(write_corrections: false)

    expect { setting.update!(write_corrections: true) }.to have_enqueued_job(MetadataWriteBackCatchUpJob)
    expect { setting.touch }.not_to have_enqueued_job(MetadataWriteBackCatchUpJob)
    expect { setting.update!(write_corrections: false) }.not_to have_enqueued_job(MetadataWriteBackCatchUpJob)
  end

  describe "reading assistant" do
    let(:setting) { described_class.instance }

    before { stub_const("ReadingAssistant::USES", %i[ recap ]) }

    it "is off by default" do
      use_ai_backend(:claude, enabled: false)
      expect(setting).to have_attributes(reading_assistant: false, reading_assistant_cloud: false)
      expect(described_class).not_to be_reading_assistant
    end

    it "cannot be turned on without a backend or a feature that uses it" do
      use_ai_backend(nil)
      expect(setting.update(reading_assistant: true)).to be(false)
      expect(setting.errors.details[:reading_assistant]).to eq([ { error: :no_key } ])

      use_ai_backend(:ollama, enabled: false)
      stub_const("ReadingAssistant::USES", [])
      expect(setting.update(reading_assistant: true)).to be(false)
      expect(setting.errors.details[:reading_assistant]).to eq([ { error: :unused } ])
    end

    it "takes a separate confirmation with a cloud model, none with a local one" do
      use_ai_backend(:claude, enabled: false)
      expect(setting.update(reading_assistant: true)).to be(false)
      expect(setting.errors.attribute_names).to eq([ :reading_assistant_cloud ])
      expect(setting.update(reading_assistant: true, reading_assistant_cloud: true)).to be(true)
      expect(described_class).to be_reading_assistant

      setting.update!(reading_assistant: false)
      expect(setting.reading_assistant_cloud).to be(false)

      use_ai_backend(:ollama, enabled: false)
      setting.update!(reading_assistant: true)
      expect(described_class).to be_reading_assistant
    end

    it "asks for the confirmation again after a time with a local model" do
      use_ai_backend(:ollama, enabled: false)
      setting.update!(reading_assistant: true, reading_assistant_cloud: true)
      expect(setting.reading_assistant_cloud).to be(false)

      use_ai_backend(:claude, enabled: false)
      expect(described_class).not_to be_reading_assistant
    end

    it "does not get in the way of the other switches when the backend is gone" do
      use_ai_backend(:ollama, enabled: false)
      setting.update!(reading_assistant: true)
      use_ai_backend(nil)

      expect(setting.update(write_corrections: false)).to be(true)
      expect(described_class).not_to be_reading_assistant
    end
  end

  describe "transcription" do
    let(:setting) { described_class.instance }

    def server(url) = stub_const("ENV", ENV.to_h.merge("SNUGREAD_TRANSCRIBE_URL" => url))

    it "is a yes to one server, asked again when its address changes" do
      server("http://whisper.example.com:8000/v1")
      setting.update!(transcription: "1")
      expect(described_class).to be_transcription

      server("https://api.example.org")
      expect(described_class).not_to be_transcription
      server("http://whisper.example.com:8000")
      expect(described_class).to be_transcription
      setting.update!(transcription: "0")
      expect(setting.transcription_host).to be_nil
    end

    it "cannot be allowed without a server" do
      server(nil)
      expect(setting.update(transcription: "1")).to be(false)
      server("file:///etc/passwd")
      expect(setting.update(transcription: "1")).to be(false)
    end
  end
end
