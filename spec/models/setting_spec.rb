require "rails_helper"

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
end
