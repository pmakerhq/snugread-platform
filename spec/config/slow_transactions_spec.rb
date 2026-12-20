require "rails_helper"

RSpec.describe "Slow transaction log" do # rubocop:disable RSpec/DescribeClass
  def publish(duration_ms)
    event = ActiveSupport::Notifications::Event.new("transaction.active_record", 0.0, duration_ms / 1000.0, SecureRandom.hex,
                                                    { connection: ActiveRecord::Base.connection, outcome: :commit })
    ActiveSupport::Notifications.publish_event(event)
  end

  it "names the job that held a transaction past the threshold, and only that one" do
    allow(Rails.logger).to receive(:warn)

    ActiveSupport::ExecutionContext.set(job: SearchIndexJob.new(1)) do
      publish(1_500)
      publish(20)
    end

    expect(Rails.logger).to have_received(:warn).once.with("Slow transaction: 1500 ms on primary by SearchIndexJob (commit)")
  end
end
