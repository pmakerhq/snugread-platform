require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 closest books", :library_roots do
  let(:user) { create(:user) }
  let(:Authorization) { "Bearer #{ApiToken.generate(user: user, name: "spec").last}" }

  path "/api/v1/books/closest" do
    get "Books closest to a description" do
      operationId "listClosestBooks"
      tags "Books"
      description "For a book the user half remembers: \"the novel with a lighthouse and two sisters\". The search is by meaning when the admin has set up an embedding model, by the words otherwise. " \
                  "Unread pages never count: neither the answers nor their order tell anything about them."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :q, in: :query, required: true, schema: { type: :string, maxLength: Api::V1::ClosestBooksController::MAX_LENGTH }, description: "What the user remembers, in any language"
      let(:q) { "they got married" }
      let!(:novel) { started_book(StartedBooks::LONG_NOVEL, description: "Five sisters live in the country.") }

      response "200", "the closest books" do
        schema "$ref" => "#/components/schemas/ClosestBooks"
        before do
          use_embeddings
          finish(user, novel)
          read_meanings
        end

        run_test! do |response|
          expect(response.parsed_body).to match("by" => "meaning", "data" => [ a_hash_including("book" => a_hash_including("id" => novel.id), "kind" => "passage", "section" => "Chapter 3", "text" => String) ])
        end

        it "gives another reader nothing of the pages they have not read" do
          get "/api/v1/books/closest", params: { q: }, headers: { "Authorization" => "Bearer #{ApiToken.generate(user: create(:user), name: "spec").last}" }
          expect(response.parsed_body["data"].pluck("kind")).to eq([ "about" ])
          expect(response.body).not_to match(StartedBooks::SPOILERS)
        end
      end

      response "200", "by the words, without a model", document: false do
        schema "$ref" => "#/components/schemas/ClosestBooks"
        let(:q) { "five sisters in a house" }

        run_test! do |response|
          expect(response.parsed_body).to match("by" => "words", "data" => [ a_hash_including("kind" => "words", "text" => a_string_starting_with("Five sisters")) ])
        end
      end

      response "400", "missing description" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:q) { nil }

        run_test!
      end

      response "422", "too long" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:q) { "a" * 501 }

        run_test!
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/VariableName
