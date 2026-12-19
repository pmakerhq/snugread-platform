require "rails_helper"

RSpec.describe Enrichment::OpenLibrary do
  subject(:client) { described_class.new }

  let(:cover_url) { "https://covers\.openlibrary\.org/b/isbn/#{EnrichmentStubs::ISBN}-L.jpg?default=false" }

  describe "#lookup" do
    before { stub_open_library_isbn }

    it "parses edition, work description and cover" do
      stub_open_library_cover(cover_url)

      result = client.lookup(isbn: "978-0-14-143951-8")

      expect(result).to have_attributes(title: "Pride and Prejudice", publisher: "Penguin Classics", published_on: Date.new(1813, 1, 28),
                                        description: "Elizabeth Bennet meets Mr Darcy.\nA novel of manners.")
      expect(result.authors).to eq([ { name: "Jane Austen", sort_name: nil, role: "author" } ])
      expect(result.cover).to include(content_type: "image/png", filename: "cover.png")
    end

    it "has no cover on 404" do
      stub_request(:get, cover_url).to_return(status: 404)
      expect(client.lookup(isbn: EnrichmentStubs::ISBN).cover).to be_nil
    end

    it "ignores covers under 100x100 and oversized ones" do
      stub_open_library_cover(cover_url, body: png(width: 1, height: 1))
      expect(client.lookup(isbn: EnrichmentStubs::ISBN).cover).to be_nil

      stub_open_library_cover(cover_url, body: "x" * (Enrichment::Cover::MAX_BYTES + 1))
      expect(client.lookup(isbn: EnrichmentStubs::ISBN).cover).to be_nil
    end

    it "skips the cover download when not wanted" do
      expect(client.lookup(isbn: EnrichmentStubs::ISBN, cover: false).title).to eq("Pride and Prejudice")
      expect(a_request(:get, /covers/)).not_to have_been_made
    end

    it "accepts a plain string work description" do
      stub_request(:get, "https://openlibrary.org/works/OL66554W.json").to_return(body: { description: "Plain." }.to_json)
      expect(client.lookup(isbn: EnrichmentStubs::ISBN, cover: false).description).to eq("Plain.")
    end

    it "tries the ISBN-10 when the ISBN-13 is unknown" do
      stub_request(:get, "https://openlibrary.org/api/books").with(query: hash_including("bibkeys" => "ISBN:#{EnrichmentStubs::ISBN}")).to_return(body: "{}")
      stub_request(:get, "https://openlibrary.org/api/books").with(query: hash_including("bibkeys" => "ISBN:0141439513"))
        .to_return(body: enrichment_fixture("open_library_books").gsub(EnrichmentStubs::ISBN, "0141439513"))

      expect(client.lookup(isbn: EnrichmentStubs::ISBN, cover: false)&.title).to eq("Pride and Prejudice")
    end

    it "returns nil for an unknown or invalid ISBN" do
      stub_request(:get, %r{openlibrary\.org/api/books}).to_return(body: "{}")
      expect(client.lookup(isbn: "9781234567897")).to be_nil
      expect(client.lookup(isbn: "nope")).to be_nil
    end
  end

  describe "#search" do
    before { stub_request(:get, "https://openlibrary.org/search.json").with(query: hash_including("limit" => "5")).to_return(body: enrichment_fixture("open_library_search")) }

    it "takes the first candidate with the exact title and author" do
      result = client.search(title: "Pride and Prejudice", author: "Jane Austen", cover: false)

      expect(result).to have_attributes(title: "Pride & Prejudice", isbn: EnrichmentStubs::ISBN, language: "en", published_on: Date.new(1813, 1, 1))
    end

    it "returns nil without an exact match" do
      expect(client.search(title: "Pride", author: "Jane Austen")).to be_nil
      expect(client.search(title: "Pride and Prejudice", author: "Charlotte Bronte")).to be_nil
    end
  end

  describe "errors" do
    it "maps 429 to RateLimited with Retry-After" do
      stub_request(:get, %r{openlibrary\.org/api/books}).to_return(status: 429, headers: { "Retry-After" => "30" })
      expect { client.lookup(isbn: EnrichmentStubs::ISBN) }.to raise_error(Enrichment::RateLimited) { expect(_1.retry_after).to eq(30) }
    end

    it "maps 5xx and timeouts to TemporaryError" do
      stub_request(:get, %r{openlibrary\.org/api/books}).to_return(status: 503)
      expect { client.lookup(isbn: EnrichmentStubs::ISBN) }.to raise_error(Enrichment::TemporaryError)

      stub_request(:get, %r{openlibrary\.org/api/books}).to_timeout
      expect { client.lookup(isbn: EnrichmentStubs::ISBN) }.to raise_error(Enrichment::TemporaryError)
    end

    it "refuses hosts outside the allowlist and plain http, including redirects" do
      stub_open_library_isbn
      stub_request(:get, /covers\.openlibrary\.org/).to_return(status: 302, headers: { "Location" => "https://evil.example.com/x.png" })

      expect(client.lookup(isbn: EnrichmentStubs::ISBN).cover).to be_nil
      expect(a_request(:get, /evil/)).not_to have_been_made
      expect { Enrichment::Http.json("http://openlibrary.org/x", provider: "t") }.to raise_error(Enrichment::BlockedHost)
    end
  end
end
