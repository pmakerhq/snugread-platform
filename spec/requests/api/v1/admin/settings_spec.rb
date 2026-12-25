require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/VariableName, RSpec/MultipleMemoizedHelpers -- rswag response groups each need their own setup

RSpec.describe "API v1 admin settings", :dictionaries, :library_roots do
  include_context "with an API token"

  path "/api/v1/admin/settings" do
    get "Read the server settings" do
      operationId "getSettings"
      tags "Administration: settings"
      description "Keys and internal addresses are never returned."
      produces "application/json"
      security [ { bearer: [] } ]

      response "200", "the settings" do
        schema "$ref" => "#/components/schemas/AdminSettings"
        before do
          use_ai_backend(:claude)
          build_stardict(dictionaries_root.join("en/words.ifo"), { "cat" => "Purrs" }, name: "Words")
          allow(Identification).to receive(:available?) { |command| command == "tesseract" }
        end

        run_test! do |response|
          expect(response.parsed_body).to eq("ai_identification" => true, "write_corrections" => true, "reading_assistant" => false, "reading_assistant_cloud" => false,
                                             "reading_assistant_available" => true, "transcription" => false, "transcription_available" => false, "ai_backend" => "claude", "public_url" => nil,
                                             "identification_sources" => %w[ isbn_text ocr cover_match open_library google_books bnf ai ], "automatic_identification" => true,
                                             "wiktionary_lookup" => false, "external_library_roots" => [ external_root.to_s ],
                                             "dictionaries" => [ { "name" => "Words", "language" => "en", "words" => 1, "state" => "waiting", "error" => nil } ], "search_by_meaning" => nil)
          expect(response.body).not_to include("sk-test")
        end
      end

      response "200", "the address of the AI server stays private", document: false do
        schema "$ref" => "#/components/schemas/AdminSettings"
        before { use_ai_backend(:ollama, enabled: false) }

        run_test! do |response|
          expect(response.parsed_body).to include("ai_identification" => false, "ai_backend" => "ollama")
          expect(response.parsed_body["identification_sources"]).not_to include("ai")
          expect(response.body).not_to include("ollama.example.com")
        end
      end

      response "200", "how far search by meaning is", document: false do
        schema "$ref" => "#/components/schemas/AdminSettings"
        before do
          allow(Rails).to receive(:cache).and_return(ActiveSupport::Cache::MemoryStore.new)
          use_embeddings
          books = create_list(:book, 2, status: "ready", title: "Emma", search_indexed_at: Time.current)
          BookMeaning.describe([ books.first ])
          Rails.cache.write(MeaningIndexJob::PROBLEM, "unreachable")
        end

        run_test! do |response|
          expect(response.parsed_body["search_by_meaning"]).to eq("model" => "embeddinggemma", "done" => 1, "total" => 2, "problem" => "unreachable")
          expect(response.body).not_to include("ollama.example.com")
        end
      end

      include_context "with refusals of non-admins"
    end

    patch "Update the server settings" do
      operationId "updateSettings"
      tags "Administration: settings"
      consumes "application/json"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/AdminSettingsUpdate" }
      let(:payload) { { ai_identification: nil, write_corrections: false } }

      response "200", "the updated settings" do
        schema "$ref" => "#/components/schemas/AdminSettings"
        before { use_ai_backend(:ollama) }

        run_test! do |response|
          expect(response.parsed_body).to include("ai_identification" => true, "write_corrections" => false)
          expect(Setting.instance).to have_attributes(ai_identification: true, write_corrections: false)
        end
      end

      include_context "with refusals of non-admins"

      response "200", "the lookup on Wiktionary", document: false do
        schema "$ref" => "#/components/schemas/AdminSettings"
        let(:payload) { { wiktionary_lookup: true } }

        run_test! { |response| expect(response.parsed_body).to include("wiktionary_lookup" => true) }
      end

      response "200", "the reading assistant, confirmed for a cloud model", document: false do
        schema "$ref" => "#/components/schemas/AdminSettings"
        let(:payload) { { reading_assistant: true, reading_assistant_cloud: true } }
        before do
          stub_const("ReadingAssistant::USES", %i[ recap ])
          use_ai_backend(:claude)
        end

        run_test! do |response|
          expect(response.parsed_body).to include("reading_assistant" => true, "reading_assistant_cloud" => true, "reading_assistant_available" => true)
        end
      end

      response "422", "the reading assistant with a cloud model and no confirmation", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { reading_assistant: true } }
        before do
          stub_const("ReadingAssistant::USES", %i[ recap ])
          use_ai_backend(:claude)
        end

        run_test! do |response|
          expect(response.parsed_body.dig("error", "details").keys).to eq([ "reading_assistant_cloud" ])
          expect(Setting.instance).not_to be_reading_assistant
        end
      end

      response "422", "AI identification without a configured backend" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { ai_identification: true } }
        before { use_ai_backend(nil) }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "details").keys).to eq([ "ai_identification" ])
          expect(Setting.instance).not_to be_ai_identification
        end
      end
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/VariableName, RSpec/MultipleMemoizedHelpers
