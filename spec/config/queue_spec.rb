require "rails_helper"

# Workers list their queues: a job on a queue no worker polls would never run.
RSpec.describe "config/queue.yml" do # rubocop:disable RSpec/DescribeClass
  let(:workers) { YAML.load(ERB.new(Rails.root.join("config/queue.yml").read).result, aliases: true).dig("production", "workers") }
  let(:polled) { workers.flat_map { Array(_1["queues"]) } }

  it "polls the queue of every job" do
    Rails.application.eager_load!
    # Active Storage and Action Mailer jobs use the default queue unless configured otherwise.
    queues = (ApplicationJob.descendants + [ Turbo::Streams::BroadcastStreamJob, SolidQueue::RecurringJob ]).map { _1.new.queue_name } +
             [ *ActiveStorage.queues.values, Rails.application.config.action_mailer.deliver_later_queue_name ].map { (_1 || "default").to_s }

    expect(queues.uniq - polled).to be_empty
  end

  it "goes on with what somebody asked for while an upload pauses the analysis" do
    expect([ ReadableFileJob, BulkOperationJob, EpubRepairJob, PdfRepairJob ].map(&:queue_name).uniq).to eq([ "requested" ])
    expect(UploadPause::QUEUES).to all(be_in(polled - %w[ requested default ]))
    expect(workers.find { Array(_1["queues"]).include?("analysis") }["queues"]).to eq(%w[ requested analysis ])
  end

  it "keeps whole-file work out of the quick jobs worker" do
    expect([ BookAnalysisJob, LibraryScanJob, ComicPageHashJob ].map(&:queue_name).uniq).to eq([ "analysis" ])
    expect(workers.find { Array(_1["queues"]).include?("default") }["queues"]).not_to include("analysis")
  end
end
