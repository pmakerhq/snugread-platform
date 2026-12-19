require "rails_helper"
require "view_component/test_helpers"
require "capybara/rspec"

RSpec.describe Stats::BarChartComponent, type: :component do
  include ViewComponent::TestHelpers
  include Capybara::RSpecMatchers

  let(:buckets) do
    [ ReadingStats::Bucket.new(Date.new(2026, 6, 13), 0), ReadingStats::Bucket.new(Date.new(2026, 6, 14), 1800),
      ReadingStats::Bucket.new(Date.new(2026, 6, 15), 3600) ]
  end

  let(:page) { Capybara.string(render_inline(described_class.new(buckets: buckets, granularity: :day, label: "Time read per day")).to_html) }

  it "draws one titled bar per bucket, the last one current" do
    expect(page).to have_css("svg[role=img] rect", count: 3)
    expect(page).to have_css("rect.sr-chart__bar--current", count: 1)
    expect(page.find_all("rect title", visible: :all).map(&:text)).to eq([ "Jun 13: 0 min", "Jun 14: 30 min", "Jun 15: 1 h 00 min" ])
  end

  it "scales bars to the peak" do
    heights = page.find_all("rect").map { |rect| rect[:height].to_f }
    expect(heights).to eq([ 0.0, 50.0, 100.0 ])
  end

  it "carries an accessible data table" do
    expect(page).to have_css("table.sr-sr-only caption", text: "Time read per day", visible: :all)
    expect(page).to have_css("table.sr-sr-only tbody tr", count: 3, visible: :all)
  end
end
