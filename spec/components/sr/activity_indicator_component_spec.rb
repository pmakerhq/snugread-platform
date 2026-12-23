require "rails_helper"
require "view_component/test_helpers"
require "capybara/rspec"

RSpec.describe Sr::ActivityIndicatorComponent, type: :component do
  include ViewComponent::TestHelpers
  include Capybara::RSpecMatchers

  let(:library) { create(:library) }

  it "renders only an empty status region when idle" do
    render_inline(described_class.new(activity: Books::LiveUpdates.activity))

    expect(rendered_content).to have_css("#activity_indicator [role=status]", visible: :all, text: "")
    expect(rendered_content).to have_no_css("button")
  end

  it "summarizes the batch and links failures to problem files for admins" do
    create(:book, library:, status: :pending, title: "Waiting")
    create(:book, library:, status: :failed, analyzed_at: Time.current, error_message: "boom", title: "Broken")

    render_inline(described_class.new(activity: Books::LiveUpdates.activity, admin: true))

    expect(rendered_content).to have_button("Analyzing 1 of 2 books")
    expect(rendered_content).to have_css("#activity_popover", visible: :all, text: "Waiting")
    expect(rendered_content).to have_css("#activity_popover a[href='/problem_files']", visible: :all)
    expect(rendered_content).to have_css("[role=status]", text: "Books are being analyzed", visible: :all)
  end

  it "shows the progress of a bulk change, then the number of jobs when several kinds run" do
    operation = BulkOperation.create!(user: create(:user, :admin), action: "set_language", book_ids: [ 1, 2, 3 ], succeeded_count: 2)
    solid_queue_job(BulkOperationJob.new(operation), :running)
    render_inline(described_class.new(activity: Books::LiveUpdates.activity))
    expect(rendered_content).to have_button("Applying a bulk change (2/3)")
    expect(rendered_content).to have_css("[role=status]", text: "Work is running in the background", visible: :all)

    solid_queue_job(SearchIndexJob.new(1))
    render_inline(described_class.new(activity: Books::LiveUpdates.activity))
    expect(rendered_content).to have_button("2 background jobs")
    expect(rendered_content).to have_css("#activity_popover li", text: "Indexing for search", visible: :all)
  end

  it "offers no problem files link to members" do
    create(:book, library:, status: :pending)
    create(:book, library:, status: :failed, analyzed_at: Time.current)

    render_inline(described_class.new(activity: Books::LiveUpdates.activity))

    expect(rendered_content).to have_no_css("#activity_popover a", visible: :all)
  end
end
