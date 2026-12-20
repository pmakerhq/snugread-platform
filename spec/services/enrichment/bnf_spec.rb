require "rails_helper"

RSpec.describe Enrichment::Bnf do
  subject(:client) { described_class.new }

  it "finds a comic by series and title, keeping writers and artists only" do
    stub = stub_bnf("bnf_ariol").with(query: hash_including("query" => 'bib.title all "Les trois baudets" and bib.title all "Ariol"'))

    result = client.search(title: "Les trois baudets", series: "Ariol")

    expect(stub).to have_been_requested
    expect(result).to have_attributes(title: "Les trois baudets", publisher: "BD kids", published_on: Date.new(2013, 1, 1), language: "fr", isbn: "9782747044622")
    expect(result.authors).to eq([ { name: "Emmanuel Guibert", sort_name: "Guibert, Emmanuel", role: "author" },
                                   { name: "Marc Boutavant", sort_name: "Boutavant, Marc", role: "author" } ])
  end

  it "matches titles without accents or punctuation, and never another title" do
    stub_bnf("bnf_ariol")

    expect(client.search(title: "les trois baudets!", series: "Ariol")).to be_present
    expect(client.search(title: "Les trois", series: "Ariol")).to be_nil
    expect(client.search(title: "Les trois baudets")).to be_nil
  end

  it "needs a matching author when it searches by author" do
    stub_bnf("bnf_ariol")

    expect(client.search(title: "Les trois baudets", author: "Emmanuel Guibert")).to be_present
    expect(client.search(title: "Les trois baudets", author: "Someone Else")).to be_nil
  end

  it "rejects matches that disagree on authors" do
    xml = enrichment_fixture("bnf_ariol", "xml")
    record = xml[%r{<srw:record>.*</srw:record>}m]
    stub_request(:get, %r{catalogue\.bnf\.fr}).to_return(body: xml.sub(record, record + record.sub("Guibert, Emmanuel", "Martin, Paul")))

    expect(client.search(title: "Les trois baudets", series: "Ariol")).to be_nil
  end

  it "looks up an ISBN" do
    stub_bnf("bnf_ariol").with(query: hash_including("query" => 'bib.isbn all "9782747044622"'))

    expect(client.lookup(isbn: "9782747044622")).to have_attributes(title: "Les trois baudets", published_on: Date.new(2013, 1, 1))
  end

  it "returns nil when nothing is found" do
    stub_bnf

    expect(client.search(title: "Les trois baudets", series: "Ariol")).to be_nil
  end
end
