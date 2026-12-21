require "rails_helper"

RSpec.describe MetadataWriteBackCatchUpJob, :library_roots do
  include ActiveJob::TestHelper

  let(:library) { create(:library) }
  let(:found) { { "title" => "open_library" } }

  def book(name, **attributes)
    create(:book, library: library, relative_path: name, status: "ready", metadata_sources: found, **attributes)
  end

  it "queues a write for each book holding corrections in a writable library, and skips the rest" do
    eligible = book("a.epub")
    edited = book("b.pdf", metadata_sources: {}, locked_fields: [ "title" ])
    book("c.cbr", format: "cbr")
    book("d.epub", removed_at: Time.current)
    book("e.epub", status: "failed")
    book("f.epub", metadata_sources: { "title" => "file" })
    read_only = create(:library, kind: :external, path: external_root.to_s, writable: false)
    create(:book, library: read_only, relative_path: "g.epub", status: "ready", metadata_sources: found)

    described_class.perform_now

    queued = enqueued_jobs.select { _1["job_class"] == "MetadataWriteBackJob" }.map { GlobalID::Locator.locate(_1["arguments"].first["_aj_globalid"]) }
    expect(queued).to contain_exactly(eligible, edited)
  end

  it "does nothing once the setting is off again" do
    book("a.epub")
    Setting.instance.update!(write_corrections: false)

    expect { described_class.perform_now }.not_to have_enqueued_job(MetadataWriteBackJob)
  end
end
