require "rails_helper"

RSpec.describe Books::Dhash do
  it "returns a stable 16 character hex hash" do
    first = described_class.call(textured_page(1))
    expect(first.hash).to match(/\A\h{16}\z/)
    expect(described_class.call(textured_page(1)).hash).to eq(first.hash)
    expect(first.uniform).to be(false)
  end

  it "keeps similar pages close and unrelated pages far apart" do
    a = described_class.call(textured_page(1)).hash
    expect(described_class.distance(a, described_class.call(textured_page(2)).hash)).to be > 10
    expect(described_class.distance(a, a)).to eq(0)
  end

  it "computes the Hamming distance of hex hashes" do
    expect(described_class.distance("0000000000000000", "000000000000000f")).to eq(4)
    expect(described_class.distance("ffffffffffffffff", "0000000000000000")).to eq(64)
  end

  it "marks solid pages as uniform" do
    expect(described_class.call(blank_page(255)).uniform).to be(true)
    expect(described_class.call(blank_page(0)).uniform).to be(true)
  end

  it "raises on undecodable bytes" do
    expect { described_class.call("not an image") }.to raise_error(Vips::Error)
  end
end
