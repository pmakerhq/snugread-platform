require "rails_helper"

RSpec.describe SortName do
  it "drops a leading article from titles" do
    expect(described_class.title("The Gate of Vale")).to eq("Gate of Vale")
    expect(described_class.title("L'Étranger")).to eq("Étranger")
    expect(described_class.title("Les Misérables")).to eq("Misérables")
    expect(described_class.title("Anathem")).to eq("Anathem")
    expect(described_class.title("The")).to eq("The")
  end

  it "builds Last, First sort names and display names" do
    expect(described_class.person("Jane Austen")).to eq("Austen, Jane")
    expect(described_class.person("Austen, Jane")).to eq("Austen, Jane")
    expect(described_class.person("Homer")).to eq("Homer")
    expect(described_class.display_person("Austen, Jane")).to eq("Jane Austen")
    expect(described_class.display_person("Jane Austen")).to eq("Jane Austen")
  end
end
