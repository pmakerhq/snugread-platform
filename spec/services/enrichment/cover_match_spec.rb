require "rails_helper"

RSpec.describe Enrichment::CoverMatch do
  let(:ours) { textured_page(1) }

  before { allow(Enrichment).to receive(:min_interval).and_return(0) }

  # Google Books editions: isbn => thumbnail bytes.
  def stub_editions(editions)
    items = editions.each_with_index.map do |(isbn, _), i|
      { volumeInfo: { industryIdentifiers: [ { type: "ISBN_13", identifier: isbn } ], imageLinks: { thumbnail: "http://books.google.com/books/content?id=#{i}" } } }
    end
    stub_request(:get, "https://www.googleapis.com/books/v1/volumes").with(query: hash_including("q" => "Astérix 12")).to_return(body: { items: }.to_json)
    editions.each_with_index { |(_, bytes), i| stub_request(:get, "https://books.google.com/books/content?id=#{i}").to_return(body: bytes) }
  end

  def larger(bytes) = Vips::Image.new_from_buffer(bytes, "").resize(3).write_to_buffer(".jpg")

  it "picks the edition whose cover looks like ours" do
    stub_editions("9782012101470" => textured_page(2), "9782207002308" => larger(ours))

    expect(described_class.call(ours, query: "Astérix 12")).to eq("9782207002308")
  end

  it "keeps nothing when no cover is close enough, or two editions tie" do
    stub_editions("9782012101470" => textured_page(2), "9782207002308" => textured_page(3))
    expect(described_class.call(ours, query: "Astérix 12")).to be_nil

    stub_editions("9782012101470" => larger(ours), "9782207002308" => larger(ours))
    expect(described_class.call(ours, query: "Astérix 12")).to be_nil
  end
end
