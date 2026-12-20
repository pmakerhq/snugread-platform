require "rails_helper"

RSpec.describe Enrichment::Run, :library_roots do
  let(:book) { create(:book, library: create(:library), isbn: EnrichmentStubs::ISBN) }

  before do
    stub_open_library_isbn
    stub_open_library_cover("https://covers\.openlibrary\.org/b/isbn/#{EnrichmentStubs::ISBN}-L.jpg?default=false")
    stub_google_books
    stub_request(:get, "https://books.google.com/books/content").with(query: hash_including("zoom" => "1")).to_return(body: png)
    stub_bnf
  end

  it "fills a book with only an ISBN: Open Library first, Google Books for the rest" do
    expect(described_class.call(book)).to eq(7)

    expect(book.reload).to have_attributes(title: "Pride and Prejudice", publisher: "Penguin Classics", language: "en", published_on: Date.new(1813, 1, 28))
    expect(book.description).to eq("Elizabeth Bennet meets Mr Darcy.\nA novel of manners.")
    expect(book.authors.map(&:name)).to eq([ "Jane Austen" ])
    expect(book.cover).to be_attached
    expect(book.metadata_sources).to include("title" => "open_library", "publisher" => "open_library", "language" => "google_books", "cover" => "open_library")
    expect(a_request(:get, %r{books\.google\.com})).not_to have_been_made
  end

  it "replaces path values but never file or user values" do
    book.assign_metadata(Extractors::Result.new(title: "From path", publisher: "Path Press"), source: "path")
    book.assign_metadata(Extractors::Result.new(publisher: "File Press", description: "From file"), source: "file")
    book.update!(locked_fields: [ "title" ])

    described_class.call(book)

    expect(book.reload).to have_attributes(title: "From path", publisher: "File Press", description: "From file", language: "en")
  end

  it "only replaces a cover that came from enrichment" do
    attach_cover(book)
    book.update!(metadata_sources: { "cover" => "file" })
    described_class.call(book)
    expect(a_request(:get, /covers\.openlibrary\.org/)).not_to have_been_made

    book.update!(metadata_sources: { "cover" => "google_books" })
    described_class.call(book)
    expect(a_request(:get, /covers\.openlibrary\.org/)).to have_been_made
  end

  it "leaves a book without ISBN untouched unless title and author match exactly" do
    book.update!(isbn: nil, title: "Pride and Prejudice")
    book.assign_metadata(Extractors::Result.new(authors: [ { name: "Jane Austen", sort_name: nil, role: "author" } ]), source: "file")
    stub_request(:get, "https://openlibrary.org/search.json").with(query: hash_including("limit" => "5")).to_return(body: enrichment_fixture("open_library_search"))
    stub_google_books("google_books_search")
    stub_open_library_cover("https://covers\.openlibrary\.org/b/id/8231856-L.jpg?default=false")

    expect(described_class.call(book)).to be_positive
    expect(book.reload.isbn).to eq(EnrichmentStubs::ISBN)

    other = create(:book, library: book.library, title: "Emma", isbn: nil)
    other.assign_metadata(Extractors::Result.new(authors: [ { name: "Jane Austen", sort_name: nil, role: "author" } ]), source: "file")
    expect(described_class.call(other)).to eq(0)
    expect(other.reload.description).to be_nil
  end

  describe "rate limits and outages" do
    before { allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new) }

    it "applies what the other providers found when one is rate limited, and cools that one down" do
      stub_request(:get, /googleapis/).to_return(status: 429)

      expect(described_class.call(book)).to be_positive
      expect(book.reload.title).to eq("Pride and Prejudice")
      expect(Enrichment.cooling_until("google_books")).to be_within(5.seconds).of(15.minutes.from_now)
    end

    it "honours Retry-After and skips a cooling provider without a request" do
      stub_request(:get, /googleapis/).to_return(status: 429, headers: { "Retry-After" => "120" })
      described_class.call(book)
      expect(Enrichment.cooling_until("google_books")).to be_within(5.seconds).of(2.minutes.from_now)

      WebMock.reset_executed_requests!
      described_class.call(create(:book, library: book.library, isbn: EnrichmentStubs::ISBN))
      expect(a_request(:get, /googleapis/)).not_to have_been_made
      expect(a_request(:get, /openlibrary\.org/)).to have_been_made.at_least_once
    end

    it "raises Unavailable with the earliest cooldown end when no provider could be asked" do
      stub_request(:get, /openlibrary\.org/).to_return(status: 429, headers: { "Retry-After" => "600" })
      stub_request(:get, /googleapis/).to_return(status: 429, headers: { "Retry-After" => "60" })
      stub_request(:get, /catalogue\.bnf\.fr/).to_return(status: 503)

      expect { described_class.call(book) }.to raise_error(Enrichment::Unavailable) { expect(_1.retry_at).to be_within(5.seconds).of(1.minute.from_now) }
      expect(book.reload.publisher).to be_nil

      WebMock.reset_executed_requests!
      expect { described_class.call(book) }.to raise_error(Enrichment::Unavailable)
      expect(a_request(:any, /.*/)).not_to have_been_made
    end
  end

  describe "comics without ISBN or author" do
    let(:comic) do
      create(:book, library: book.library, format: "cbz", relative_path: "Ariol - Les trois baudets.cbz", isbn: nil).tap do
        _1.assign_metadata(Extractors::Result.new(title: "Les trois baudets", series: "Ariol"), source: "path")
      end
    end

    it "asks the BnF only, by series and title, and fills authors and publisher" do
      stub_bnf("bnf_ariol")

      expect(described_class.call(comic)).to be_positive

      expect(comic.reload.authors.map(&:name)).to eq([ "Emmanuel Guibert", "Marc Boutavant" ])
      expect(comic).to have_attributes(title: "Les trois baudets", publisher: "BD kids", language: "fr", isbn: "9782747044622")
      expect(comic.metadata_sources).to include("authors" => "bnf", "series" => "path")
      expect(a_request(:get, /openlibrary|googleapis/)).not_to have_been_made
    end

    it "applies nothing when the BnF title differs" do
      stub_bnf("bnf_ariol")
      comic.assign_metadata(Extractors::Result.new(title: "Une jolie vache"), source: "path")

      expect(described_class.call(comic)).to eq(0)
      expect(comic.reload.authors).to be_empty
    end

    it "is skipped for a book that is not a comic" do
      comic.update!(format: "epub")

      expect(described_class.call(comic)).to eq(0)
      expect(a_request(:any, /.*/)).not_to have_been_made
    end
  end

  describe "identification" do
    let(:comic) do
      create(:book, library: book.library, format: "cbz", relative_path: "scan.cbz", isbn: nil).tap do
        _1.assign_metadata(Extractors::Result.new(title: "scan"), source: "path")
      end
    end

    it "looks up the ISBN identified from the file, recorded with its evidence" do
      allow(Identification).to receive(:call).and_return(Identification::Result.new(isbn: EnrichmentStubs::ISBN, evidence: "isbn_barcode", position: nil))

      expect(described_class.call(comic)).to be_positive
      expect(comic.reload).to have_attributes(isbn: EnrichmentStubs::ISBN, title: "Pride and Prejudice")
      expect(comic.metadata_sources).to include("isbn" => "isbn_barcode", "title" => "open_library")
    end

    it "identifies a book by its cover when the lookups give no ISBN" do
      allow(Identification).to receive(:call).and_return(nil)
      attach_cover(comic)
      comic.update!(metadata_sources: comic.metadata_sources.merge("cover" => "file"))
      allow(Enrichment::CoverMatch).to receive(:call).with(kind_of(String), query: "scan", language: nil).and_return(EnrichmentStubs::ISBN)

      described_class.call(comic)
      expect(comic.reload).to have_attributes(isbn: EnrichmentStubs::ISBN, title: "Pride and Prejudice")
      expect(comic.metadata_sources).to include("isbn" => "cover_match")
    end

    it "leaves tool names out of the cover search" do
      allow(Identification).to receive(:call).and_return(nil)
      comic.assign_metadata(Extractors::Result.new(series: "Astérix", authors: [ { name: "CBZ and CBR to PDF Converter", sort_name: nil, role: "author" } ]), source: "path")
      attach_cover(comic)
      comic.update!(metadata_sources: comic.metadata_sources.merge("cover" => "file"))
      allow(Enrichment::CoverMatch).to receive(:call).and_return(nil)

      described_class.call(comic)
      expect(Enrichment::CoverMatch).to have_received(:call).with(kind_of(String), query: "Astérix scan", language: nil)
    end

    it "never identifies a book that has an ISBN, nor matches a cover that came from a lookup" do
      allow(Identification).to receive(:call)
      allow(Enrichment::CoverMatch).to receive(:call)
      described_class.call(book)

      attach_cover(comic)
      comic.update!(metadata_sources: comic.metadata_sources.merge("cover" => "google_books"))
      described_class.call(comic)

      expect(Identification).to have_received(:call).once
      expect(Enrichment::CoverMatch).not_to have_received(:call)
    end
  end

  it "does nothing for a book without ISBN, title or author" do
    expect(described_class.call(create(:book, library: book.library))).to eq(0)
    expect(a_request(:any, /.*/)).not_to have_been_made
  end
end
