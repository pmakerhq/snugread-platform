require "rails_helper"

RSpec.describe SmartShelf do
  def titles(key) = described_class.find!(key).relation.pluck(:title)

  it "lists the three built-in shelves" do
    expect(described_class.all.map(&:key)).to eq(%w[ no_cover incomplete_series recently_added ])
  end

  it "rejects unknown keys" do
    expect { described_class.find!("nope") }.to raise_error(ActiveRecord::RecordNotFound)
  end

  describe "no_cover" do
    it "lists browsable books without a cover" do
      covered = create(:book, title: "Covered")
      attach_cover(covered)
      create(:book, title: "Bare", sort_title: "bare")
      create(:book, title: "Failed", status: "failed")
      expect(titles("no_cover")).to eq([ "Bare" ])
    end
  end

  describe "incomplete_series" do
    def series_with(name, *positions)
      series = Series.create!(name: name)
      positions.each { |position| create(:book, series: series, series_position: position, title: "#{name} #{position.inspect}") }
    end

    it "lists books of series with a gap, ignoring complete, single-volume and fractional-only cases" do # rubocop:disable RSpec/ExampleLength
      series_with("Gap", 1, 3)
      series_with("Starts at two", 2)
      series_with("Complete", 1, 2, 3)
      series_with("Single", 1)
      series_with("Fractional", 1, 1.5, 2)
      series_with("Unnumbered", nil, nil)
      series_with("Duplicates", 1, 1, 2)
      expect(titles("incomplete_series")).to eq([ "Gap 1", "Gap 3", "Starts at two 2" ])
    end

    it "ignores books that are not browsable when counting volumes" do
      series = Series.create!(name: "Hidden gap")
      create(:book, series: series, series_position: 1)
      create(:book, series: series, series_position: 2, status: "failed")
      expect(titles("incomplete_series")).to be_empty
    end
  end

  describe "recently_added" do
    it "lists books of the last 30 days, newest first" do
      travel_to Time.zone.local(2026, 6, 30) do
        create(:book, title: "Old", created_at: 31.days.ago)
        create(:book, title: "Edge", created_at: 29.days.ago)
        create(:book, title: "New", created_at: 1.day.ago)
        expect(titles("recently_added")).to eq(%w[ New Edge ])
      end
    end
  end
end
