require "rails_helper"

# Enrichment::Run with AI identification as the last resort.
RSpec.describe Enrichment::Run, :library_roots do
  let(:library) { create(:library) }
  let(:book) do
    build_cbz(Pathname(library.path).join("Ariol/Ariol 01.cbz"))
    create(:book, library:, relative_path: "Ariol/Ariol 01.cbz", format: "cbz", status: "ready").tap do |book|
      book.assign_metadata(Extractors::Result.new(title: "Ariol 01", series: "Ariol", series_position: 1), source: "path")
    end
  end
  let(:ariol) do
    ai_answer("title" => "Les trois baudets", "authors" => [ "Emmanuel Guibert", "Marc Boutavant" ], "series" => "Ariol",
              "series_position" => 1, "publisher" => nil, "confidence" => "medium")
  end

  before do
    allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
    stub_request(:get, %r{openlibrary\.org/search\.json}).to_return(body: { docs: [] }.to_json)
    stub_request(:get, %r{googleapis\.com}).to_return(body: { totalItems: 0 }.to_json)
    stub_bnf
    use_ai_backend(:claude)
  end

  def confirm_with_bnf
    stub_bnf("bnf_ariol").with(query: hash_including("query" => 'bib.title all "Les trois baudets" and bib.author all "Emmanuel Guibert"'))
  end

  it "asks nothing when the local identification found the book and a provider confirmed it" do
    allow(Identification).to receive(:call).and_return(Identification::Result.new(isbn: "9782747044622", evidence: "isbn_barcode", position: nil))
    stub_request(:get, %r{openlibrary\.org/api/books}).to_return(body: "{}")
    stub_request(:get, %r{googleapis\.com}).to_return(body: { totalItems: 0 }.to_json)
    stub_bnf("bnf_ariol")

    described_class.call(book)

    expect(book.reload.metadata_sources).to include("isbn" => "isbn_barcode", "authors" => "bnf")
    expect(a_request(:post, AiIdentificationStubs::ANTHROPIC_URL)).not_to have_been_made
  end

  it "asks nothing when the setting is off" do
    Setting.instance.update!(ai_identification: false)
    described_class.call(book)

    expect(a_request(:post, AiIdentificationStubs::ANTHROPIC_URL)).not_to have_been_made
    expect(book.reload.identified_at).to be_nil
  end

  it "applies an answer a provider confirms, as the provider's, and the rest of it below the providers" do
    stub_claude(ariol)
    confirm_with_bnf

    described_class.call(book)

    book.reload
    expect(book.ai_suggestion).to be_nil
    expect(book).to have_attributes(title: "Les trois baudets", publisher: "BD kids", isbn: "9782747044622", identified_at: be_present)
    expect(book.authors.map(&:name)).to eq([ "Emmanuel Guibert", "Marc Boutavant" ])
    expect(book.series.name).to eq("Ariol")
    expect(book.metadata_sources).to include("title" => "bnf", "authors" => "bnf", "series" => "ai", "series_position" => "ai")
  end

  it "applies an unconfirmed answer only when the model is sure, never over file or user values" do
    stub_claude(ariol)
    described_class.call(book)
    expect(book.reload.authors).to be_empty
    expect(book.title).to eq("Ariol 01")
    expect(book.ai_suggestion).to include("title" => "Les trois baudets", "authors" => [ "Emmanuel Guibert", "Marc Boutavant" ],
                                          "series_position" => "1", "confidence" => "medium")
    expect(book).to be_needs_review

    book.update!(identified_at: nil, locked_fields: [ "title" ])
    book.assign_metadata(Extractors::Result.new(publisher: "From the file"), source: "file")
    stub_claude(ariol.merge("confidence" => "high", "publisher" => "Guess"))
    described_class.call(book)

    book.reload
    expect(book.authors.map(&:name)).to eq([ "Emmanuel Guibert", "Marc Boutavant" ])
    expect(book.metadata_sources["authors"]).to eq("ai")
    expect(book).to have_attributes(title: "Ariol 01", publisher: "From the file")
  end

  it "still asks for a review of what it filled in on its own" do
    stub_claude(ariol.merge("confidence" => "high"))
    described_class.call(book)

    expect(book.reload.authors.map(&:name)).to eq([ "Emmanuel Guibert", "Marc Boutavant" ])
    expect(book.ai_suggestion).to be_present
  end

  it "identifies a book once: a second enrichment asks nothing" do
    stub_claude(ariol)
    described_class.call(book)
    described_class.call(book)

    expect(a_request(:post, AiIdentificationStubs::ANTHROPIC_URL)).to have_been_made.once
  end

  it "skips a book that already has a trustworthy title, author and series" do
    book.assign_metadata(Extractors::Result.new(title: "Les trois baudets", authors: [ { name: "Emmanuel Guibert", sort_name: nil, role: "writer" } ],
                                                series: "Ariol"), source: "file")
    described_class.call(book)

    expect(a_request(:post, AiIdentificationStubs::ANTHROPIC_URL)).not_to have_been_made
  end

  it "cools the backend down on 429 and never fails the enrichment" do
    stub_claude(status: 429, headers: { "Retry-After" => "120" })

    expect { described_class.call(book) }.not_to raise_error
    expect(Enrichment.cooling_until("anthropic")).to be_within(5.seconds).of(2.minutes.from_now)
    expect(book.reload.identified_at).to be_nil

    described_class.call(book)
    expect(a_request(:post, AiIdentificationStubs::ANTHROPIC_URL)).to have_been_made.once
  end

  it "keeps the book as it is when the model refuses" do
    stub_claude(stop_reason: "refusal")

    expect { described_class.call(book) }.not_to(change { book.reload.metadata_sources })
    expect(book.identified_at).to be_present
  end

  describe ".suggest" do
    it "keeps even a confirmed answer in the review queue and changes nothing else" do
      book.assign_metadata(Extractors::Result.new(title: "Les trois baudets", authors: [ { name: "Emmanuel Guibert", role: "author" } ]), source: "file")
      stub_claude(ariol)
      confirm_with_bnf

      expect { described_class.suggest(book) }.not_to(change { book.reload.metadata_sources })
      expect(book.ai_suggestion).to include("confirmed_by" => "bnf", "title" => "Les trois baudets", "publisher" => "BD kids")
    end

    it "queues no review when the answer changes nothing, and keeps the book verified" do
      book.assign_metadata(Extractors::Result.new(title: "Les  trois Baudets", authors: [ { name: "Marc Boutavant", role: "author" }, { name: "Emmanuel Guibert", role: "author" } ],
                                                  language: "fr"), source: "file")
      book.update_columns(verified_at: 1.day.ago)
      stub_claude(ariol)

      described_class.suggest(book)

      expect(book.reload).to have_attributes(ai_suggestion: nil, verified_at: be_present, identified_at: be_present)
    end

    it "raises when there is no answer, the backend is busy or the setting is off" do
      stub_claude(stop_reason: "refusal")
      expect { described_class.suggest(book) }.to raise_error(described_class::NoAnswer)

      stub_claude(status: 429, headers: { "Retry-After" => "120" })
      expect { described_class.suggest(book) }.to raise_error(Enrichment::RateLimited)
      expect { described_class.suggest(book) }.to raise_error(Enrichment::Unavailable)

      Setting.instance.update!(ai_identification: false)
      expect { described_class.suggest(book) }.to raise_error(Enrichment::Unavailable)
    end
  end
end
