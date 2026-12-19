require "rails_helper"

RSpec.describe "config/recurring.yml", :library_roots do # rubocop:disable RSpec/DescribeClass
  include ActiveJob::TestHelper

  %w[ production development ].each do |env|
    it "schedules an hourly library rescan in #{env}" do
      task = Rails.application.config_for(:recurring, env: env).fetch(:rescan_libraries)
      expect(task[:schedule]).to eq("every hour")
      library = create(:library)
      clear_enqueued_jobs
      expect { eval(task[:command]) }.to have_enqueued_job(LibraryScanJob).with(library) # rubocop:disable Security/Eval
    end
  end
end
