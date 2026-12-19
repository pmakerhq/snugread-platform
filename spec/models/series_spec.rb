require "rails_helper"

# == Schema Information
#
# Table name: series
#
#  id              :integer          not null, primary key
#  name            :string           not null
#  normalized_name :string           not null
#  sort_name       :string           not null
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#
# Indexes
#
#  index_series_on_normalized_name  (normalized_name) UNIQUE
#  index_series_on_sort_name        (sort_name)
#
RSpec.describe Series do
  subject { described_class.new(name: "Sample") }

  it { is_expected.to validate_presence_of(:name) }
  it { is_expected.to have_many(:books) }

  it "drops a leading article from the sort name" do
    expect(described_class.create!(name: "The Lantern Cycle").sort_name).to eq("Lantern Cycle")
  end

  it "normalizes case, accents and spacing" do
    record = described_class.create!(name: "  Élodie   Café ")
    expect(record.normalized_name).to eq("elodie cafe")
    expect { described_class.create!(name: "ELODIE CAFE") }.to raise_error(ActiveRecord::RecordInvalid)
  end

  it ".for_name finds spellings of the same name and creates only once" do
    first = described_class.for_name("Élodie Café")
    expect { expect(described_class.for_name("elodie  cafe")).to eq(first) }.not_to change(described_class, :count)
  end
end
