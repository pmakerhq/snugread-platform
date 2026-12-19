require "rails_helper"

RSpec.describe LibraryWatcher, :library_roots do
  include ActiveJob::TestHelper

  subject(:watcher) { described_class.new(polling: true) }

  let!(:one) { create(:library) }
  let!(:two) { create(:library) }

  after { watcher.stop }

  describe "#changed" do
    before { clear_enqueued_jobs }

    it "enqueues one scan per affected library" do
      paths = [ "#{one.path}/a.epub", "#{one.path}/sub/b.epub", "#{two.path}/c.epub" ]
      expect { watcher.changed(paths) }.to have_enqueued_job(LibraryScanJob).exactly(2).times
      expect(LibraryScanJob).to have_been_enqueued.with(one)
      expect(LibraryScanJob).to have_been_enqueued.with(two)
    end

    it "ignores paths outside libraries and sibling folders sharing a prefix" do
      expect { watcher.changed([ "/elsewhere/a.epub", "#{one.path}-other/a.epub" ]) }.not_to have_enqueued_job(LibraryScanJob)
    end
  end

  describe "#refresh" do
    it "restarts the listener only when the library list changes" do
      listener = instance_double(Listen::Listener, start: true, stop: true)
      allow(Listen).to receive(:to).and_return(listener)

      watcher.refresh
      watcher.refresh
      expect(Listen).to have_received(:to).once.with(*[ one.path, two.path ].sort, hash_including(wait_for_delay: 5, force_polling: true))

      create(:library)
      watcher.refresh
      expect(Listen).to have_received(:to).twice
      expect(listener).to have_received(:stop).once
    end
  end

  describe "#run" do
    it "logs and stops on a listener error" do
      allow(Listen).to receive(:to).and_raise(Listen::Error::INotifyMaxWatchesExceeded)
      logger = instance_double(Logger, error: nil)
      described_class.new(logger: logger).run
      expect(logger).to have_received(:error).with(/relying on the hourly rescan/)
    end
  end

  it "scans a library when a file is dropped (polling)", :slow do
    dir = Pathname(one.path)
    thread = Thread.new { watcher.refresh; sleep }
    sleep 1
    clear_enqueued_jobs
    File.write(dir.join("new.epub"), "x")
    Timeout.timeout(15) { sleep 0.5 until enqueued_jobs.any? { |job| job[:job] == LibraryScanJob } }
    expect(enqueued_jobs.map { |job| job[:job] }).to include(LibraryScanJob)
  ensure
    thread&.kill
  end
end
