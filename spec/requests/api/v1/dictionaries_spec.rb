require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/MultipleMemoizedHelpers, RSpec/ScatteredSetup, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 dictionaries", :dictionaries do
  let(:user) { create(:user) }
  let(:plaintext) { ApiToken.generate(user: user, name: "spec").last }
  let(:Authorization) { "Bearer #{plaintext}" }
  let(:book) { create(:book, format: "epub", status: "ready", language: "en") }
  let(:book_id) { book.id }

  before do
    build_stardict(dictionaries_root.join("en/words.ifo"), { "study" => "<b>To learn</b><script>x</script>" }, name: "Words", types: "h")
    build_stardict(dictionaries_root.join("fr/mots.ifo"), { "chat" => "Félin" }, name: "Mots")
    DictionaryIndexJob.perform_now
  end

  path "/api/v1/books/{book_id}/dictionaries" do
    parameter name: :book_id, in: :path, schema: { type: :integer, format: :int64 }

    get "List the dictionaries that can answer for a book" do
      operationId "listBookDictionaries"
      tags "Dictionaries"
      description "The dictionaries an admin added to the server, for the language of the book. Offer to look up a word only when " \
                  "there is one, or when `wiktionary` is true."
      produces "application/json"
      security [ { bearer: [] } ]

      response "200", "the dictionaries" do
        schema "$ref" => "#/components/schemas/BookDictionaries"

        run_test! do |response|
          expect(response.parsed_body).to eq("dictionaries" => [ { "name" => "Words", "language" => "en", "words" => 1 } ], "wiktionary" => false)
        end
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown book" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:book_id) { 0 }

        run_test!
      end
    end
  end

  path "/api/v1/books/{book_id}/definitions" do
    parameter name: :book_id, in: :path, schema: { type: :integer, format: :int64 }
    parameter name: :word, in: :query, required: true, schema: { type: :string, maxLength: Dictionaries::Lookup::MAX_LENGTH }, description: "As it is written in the book"

    get "Look up a word of a book" do
      operationId "listBookDefinitions"
      tags "Dictionaries"
      description "Case, accents, punctuation and most inflections do not matter. The dictionaries of the server answer first. Only when they " \
                  "know nothing and an admin allowed it, the word alone is sent to Wiktionary."
      produces "application/json"
      security [ { bearer: [] } ]
      let(:word) { "Studies." }

      response "200", "the entries, none when no dictionary knows the word" do
        schema "$ref" => "#/components/schemas/DefinitionList"

        run_test! do |response|
          expect(response.parsed_body).to eq("word" => "Studies", "wiktionary_unavailable" => false,
                                             "definitions" => [ { "headword" => "study", "html" => "<div><b>To learn</b></div>", "source" => "Words", "url" => nil } ])
        end
      end

      response "200", "nothing from a dictionary in another language", document: false do
        schema "$ref" => "#/components/schemas/DefinitionList"
        let(:word) { "chat" }

        run_test! { |response| expect(response.parsed_body["definitions"]).to eq([]) }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown book" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:book_id) { 0 }

        run_test!
      end

      response "422", "no word, or one that is too long" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:word) { "a" * 101 }

        run_test! { |response| expect(response.parsed_body.dig("error", "code")).to eq("invalid_word") }
      end
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/MultipleMemoizedHelpers, RSpec/ScatteredSetup, RSpec/VariableName
