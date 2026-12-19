require "rails_helper"

RSpec.describe Enrichment::GoogleBooks do
  subject(:client) { described_class.new }

  describe "#lookup" do
    it "takes the first volume carrying the ISBN and parses every field" do
      stub_google_books
      stub_request(:get, "https://books.google.com/books/content").with(query: hash_including("zoom" => "1")).to_return(body: png)

      result = client.lookup(isbn: "0141439513")

      expect(result).to have_attributes(title: "Pride and Prejudice", publisher: "Google Classics", published_on: Date.new(2003, 5, 1),
                                        language: "en", description: "Elizabeth Bennet meets Mr Darcy.\nA novel of manners.")
      expect(result.authors.map { _1[:name] }).to eq([ "Jane Austen" ])
      expect(result.cover[:content_type]).to eq("image/png")
    end

    it "sends the API key when configured" do
      stub = stub_request(:get, "https://www.googleapis.com/books/v1/volumes").with(query: { "q" => "isbn:#{EnrichmentStubs::ISBN}", "key" => "k3y" }).to_return(body: "{}")
      stub_const("ENV", ENV.to_hash.merge("GOOGLE_BOOKS_API_KEY" => "k3y"))

      client.lookup(isbn: EnrichmentStubs::ISBN)

      expect(stub).to have_been_requested
    end

    it "returns nil when no volume has the ISBN" do
      stub_google_books
      expect(client.lookup(isbn: "9781234567890")).to be_nil
    end
  end

  describe "#search" do
    it "needs an exact title and author" do
      stub_google_books("google_books_search")

      expect(client.search(title: "pride and prejudice", author: "Jane Austen", cover: false)).to have_attributes(isbn: EnrichmentStubs::ISBN, published_on: Date.new(1813, 1, 1))
      expect(client.search(title: "Pride and Prejudice", author: "Someone Else", cover: false)).to be_nil
    end
  end

  it "maps 429 and 5xx" do
    stub_request(:get, /googleapis/).to_return(status: 429)
    expect { client.lookup(isbn: EnrichmentStubs::ISBN) }.to raise_error(Enrichment::RateLimited)

    stub_request(:get, /googleapis/).to_return(status: 500)
    expect { client.lookup(isbn: EnrichmentStubs::ISBN) }.to raise_error(Enrichment::TemporaryError)
  end
end
