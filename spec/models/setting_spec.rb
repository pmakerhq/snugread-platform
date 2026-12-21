require "rails_helper"

RSpec.describe Setting do
  it "writes corrections into files by default" do
    expect(described_class.instance.write_corrections).to be(true)
  end

  it "catches up on earlier corrections when writing is turned on, not on other changes" do
    setting = described_class.instance
    setting.update!(write_corrections: false)

    expect { setting.update!(write_corrections: true) }.to have_enqueued_job(MetadataWriteBackCatchUpJob)
    expect { setting.touch }.not_to have_enqueued_job(MetadataWriteBackCatchUpJob)
    expect { setting.update!(write_corrections: false) }.not_to have_enqueued_job(MetadataWriteBackCatchUpJob)
  end
end
