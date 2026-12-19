require "rails_helper"

RSpec.describe Books::Isbn do
  it "normalizes valid ISBN-13 and ISBN-10 to a bare ISBN-13" do
    expect(described_class.normalize("978-0-306-40615-7")).to eq("9780306406157")
    expect(described_class.normalize("0-306-40615-2")).to eq("9780306406157")
    expect(described_class.normalize("080442957X")).to eq("9780804429573")
  end

  it "rejects a wrong checksum or shape" do
    expect([ "9780306406158", "0306406153", "12345", "abc", nil ].map { described_class.normalize(_1) }).to all(be_nil)
  end
end
