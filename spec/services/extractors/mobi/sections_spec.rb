require "rails_helper"

# spec/system/read_text_spec.rb compares the same files with the real reader.
RSpec.describe Extractors::Mobi::Sections do
  def sections(name) = File.open(file_fixture("conversion/#{name}"), "rb") { |file| described_class.new(file).to_a }
  def titles(name) = sections(name).map { |html, _| Extractors.plain_text(html).to_s.lines.first.to_s.chomp }

  it "cuts a MOBI 6 text at its page breaks" do
    expect(titles("alice.mobi").first(3)).to eq([ "Table of Contents", "Down the Rabbit-Hole", "The Pool of Tears" ])
    expect(sections("alice.mobi").map(&:last)).to eq([ 448, 875, 377, 368, 56 ])
  end

  it "cuts a KF8 text at its documents, and reads the KF8 half of a combined file" do
    expect(titles("alice.azw3")).to start_with("Down the Rabbit-Hole", "The Pool of Tears")
    expect(titles("both.mobi").first(3)).to eq(titles("alice.azw3").first(3))
    expect(sections("both.mobi").map(&:last)).to eq([ 1327, 809, 745, 662 ])
  end
end
