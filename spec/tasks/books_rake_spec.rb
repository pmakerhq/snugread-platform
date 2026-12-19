require "rails_helper"
require "rake"

# rubocop:disable RSpec/DescribeClass
RSpec.describe "snugread:books:reading_time" do
  include ActiveJob::TestHelper

  before do
    Rails.application.load_tasks unless Rake::Task.task_defined?("snugread:books:reading_time")
    Rake::Task["snugread:books:reading_time"].reenable
  end

  it "enqueues analysis only for ready books without a reading time" do
    todo = create(:book, status: :ready)
    create(:book, status: :ready, word_count: 500)
    create(:book, status: :failed)

    expect { Rake::Task["snugread:books:reading_time"].invoke }.to output(/1 books/).to_stdout
    expect(enqueued_jobs.select { _1["job_class"] == "BookAnalysisJob" }.map { _1["arguments"].first["_aj_globalid"] }).to eq([ todo.to_global_id.to_s ])
  end
end
# rubocop:enable RSpec/DescribeClass
