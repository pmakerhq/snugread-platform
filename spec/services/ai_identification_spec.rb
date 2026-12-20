require "rails_helper"

RSpec.describe AiIdentification, :library_roots do
  let(:library) { create(:library) }

  def comic_book
    path = Pathname(library.path).join("Astérix/Astérix 05.cbz")
    build_cbz(path, entries: (1..6).to_h { [ "p#{_1}.png", textured_page(_1) ] })
    create(:book, library:, relative_path: "Astérix/Astérix 05.cbz", format: "cbz", title: "Astérix 05", status: "ready")
  end

  describe ".backend" do
    it "prefers a local Ollama over Anthropic, and is nil without either" do
      use_ai_backend(nil)
      expect(described_class.backend).to be_nil
      expect(described_class).not_to be_available

      use_ai_backend(:claude, enabled: false)
      expect(described_class.backend).to eq(AiIdentification::Claude)

      stub_const("ENV", ENV.to_h.merge("OLLAMA_URL" => "http://ollama.example.com:11434"))
      expect(described_class.backend).to eq(AiIdentification::Ollama)
    end
  end

  describe ".answer" do
    it "keeps only what fits the schema" do
      answer = described_class.answer(ai_answer("isbn" => "978-0-14-143951-8", "language" => "fr-FR", "read_on_pages" => %w[ title bogus ]))

      expect(answer).to have_attributes(title: "Le Tour de Gaule", authors: [ "René Goscinny", "Albert Uderzo" ], series: "Astérix",
                                        series_position: 5, language: "fr", isbn: "9780141439518", read: [ "title" ])
      expect(answer).to be_high
      expect(described_class.answer(ai_answer("title" => " "))).to be_nil
      expect(described_class.answer(ai_answer("confidence" => "certain"))).to be_nil
      expect(described_class.answer([ "not", "a", "hash" ])).to be_nil
    end
  end

  describe AiIdentification::Request do
    it "sends at most four re-encoded page images and, as text, only the path and current metadata" do
      book = comic_book
      book.assign_metadata(Extractors::Result.new(authors: [ { name: "CBZ and CBR to PDF Converter", sort_name: nil, role: "author" } ]), source: "file")
      request = described_class.new(book)

      expect(request.images.size).to eq(4)
      request.images.each do |image|
        expect(Marcel::MimeType.for(StringIO.new(image))).to eq("image/jpeg")
      end
      expect(request.text).to include("Astérix/Astérix 05.cbz", "CBZ and CBR to PDF Converter")
    end

    it "never sends the text of a book, nor its bytes: an EPUB gives its cover image only" do
      path = Pathname(library.path).join("emma.epub")
      sample_books.epub(path, title: "Emma", author: "Jane Austen", text: "SECRET-BODY-TEXT")
      book = create(:book, library:, relative_path: "emma.epub", status: "ready")
      BookAnalysisJob.perform_now(book)
      request = described_class.new(book.reload)

      expect(Books::TextExtractor.each_chunk(book).to_a.join).to include("SECRET-BODY-TEXT")
      expect(request.text).not_to include("SECRET-BODY-TEXT")
      expect(request.images.size).to eq(1)
      expect(request.images.first).not_to eq(book.cover.download)
      expect(request.images.join).not_to include(path.binread.byteslice(0, 64))
    end

    it "renders the first pages of a PDF without sending its text" do
      path = Pathname(library.path).join("scan.pdf")
      sample_books.pdf(path, title: "Scan", pages: 6)
      book = create(:book, library:, relative_path: "scan.pdf", format: "pdf", status: "ready")
      request = described_class.new(book)

      expect(request.images.size).to eq(4)
      expect(request.text).not_to include(Books::TextExtractor.each_chunk(book).first.to_s.first(20).presence || "\0")
    end
  end

  shared_examples "a backend that only sends images and hints" do |url|
    it "sends the same payload rules" do
      book = comic_book
      described_class.call(book)

      expect(a_request(:post, url).with { |request|
        body = request.body
        body.include?("Astérix 05.cbz") && !body.include?("PK\u0003\u0004") && body.scan(%r{/9j/}).size == 4
      }).to have_been_made
    end
  end

  context "with Claude" do
    before do
      use_ai_backend(:claude)
      stub_claude
    end

    it "returns the structured answer and logs token usage only" do
      allow(Rails.logger).to receive(:info).and_call_original

      expect(described_class.call(comic_book)).to have_attributes(title: "Le Tour de Gaule", series_position: 5)
      expect(Rails.logger).to have_received(:info).with(/via anthropic: 4 image\(s\), input_tokens=4200 output_tokens=90/)
      expect(a_request(:post, AiIdentificationStubs::ANTHROPIC_URL).with { |request|
        json = JSON.parse(request.body)
        json["model"] == "claude-haiku-5-5" && json.dig("output_config", "format", "type") == "json_schema" &&
          request.headers.values_at("X-Api-Key", "Authorization").compact.first.to_s.end_with?("sk-test")
      }).to have_been_made
    end

    it "returns nil on a refusal or a malformed answer" do
      stub_claude(stop_reason: "refusal")
      expect(described_class.call(comic_book)).to be_nil

      stub_claude(text: "not json")
      expect(described_class.call(Book.last)).to be_nil
    end

    it "raises RateLimited with Retry-After on 429, TemporaryError on 5xx" do
      book = comic_book
      stub_claude(status: 429, headers: { "Retry-After" => "30" })
      expect { described_class.call(book) }.to raise_error(Enrichment::RateLimited) { expect(_1.retry_after).to eq(30) }

      stub_request(:post, AiIdentificationStubs::ANTHROPIC_URL).to_return(status: 500, body: "{}")
      expect { described_class.call(book) }.to raise_error(Enrichment::TemporaryError)
    end

    it_behaves_like "a backend that only sends images and hints", AiIdentificationStubs::ANTHROPIC_URL
  end

  context "with Ollama" do
    before do
      use_ai_backend(:ollama)
      stub_ollama
    end

    it "asks the configured model with the JSON schema as format" do
      stub_const("ENV", ENV.to_h.merge("OLLAMA_MODEL" => "qwen2.5vl"))

      expect(described_class.call(comic_book)).to have_attributes(title: "Le Tour de Gaule")
      expect(a_request(:post, AiIdentificationStubs::OLLAMA_URL).with { |request|
        json = JSON.parse(request.body)
        json["model"] == "qwen2.5vl" && json["stream"] == false && json.dig("format", "required").include?("confidence") &&
          json["messages"].last["images"].size == 4
      }).to have_been_made
    end

    it "returns nil for an unknown model or a cut-off answer, raises TemporaryError when down" do
      book = comic_book
      stub_ollama(status: 404)
      expect(described_class.call(book)).to be_nil

      stub_ollama(done_reason: "length")
      expect(described_class.call(book)).to be_nil

      stub_request(:post, AiIdentificationStubs::OLLAMA_URL).to_raise(Errno::ECONNREFUSED)
      expect { described_class.call(book) }.to raise_error(Enrichment::TemporaryError)
    end

    it_behaves_like "a backend that only sends images and hints", AiIdentificationStubs::OLLAMA_URL
  end
end
