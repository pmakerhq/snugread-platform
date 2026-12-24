require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/MultipleMemoizedHelpers, RSpec/ScatteredSetup, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 story so far and characters", :library_roots do
  include ActiveJob::TestHelper

  let(:user) { create(:user) }
  let(:plaintext) { ApiToken.generate(user:, name: "spec").last }
  let(:Authorization) { "Bearer #{plaintext}" }
  let(:book) { started_book(StartedBooks::LONG_NOVEL) }
  let(:book_id) { book.id }

  before { read_until(user, book, 2, 1) }

  path "/api/v1/books/{book_id}/recap" do
    parameter name: :book_id, in: :path, schema: { type: :integer, format: :int64 }

    get "Read the story so far" do
      operationId "getRecap"
      tags "Reading assistant"
      description <<~TEXT
        What helps to pick up a book again: where the user stopped, their last highlights, the chapters behind them and the earlier
        volumes of the series they finished. Nothing comes from pages they have not read: it follows the saved position, also when
        they go back. A book whose text is not known (comics, scanned PDFs, not indexed yet) is never `started`.
        Offer it once to someone who opens a book left for 14 days or more, without interrupting them.
        With the reading assistant, `requestRecap` adds a summary, chapter by chapter.
      TEXT
      produces "application/json"
      security [ { bearer: [] } ]

      response "200", "the story so far" do
        schema "$ref" => "#/components/schemas/Recap"
        before { create(:annotation, user:, book:, text: "let at last", locator: { "href" => "OEBPS/c0.xhtml", "locations" => { "cfi" => "epubcfi(/6/2!/4/2,/1:0,/1:5)", "totalProgression" => 0.01 } }) }

        run_test! do |response|
          body = response.parsed_body
          expect(body).to include("started" => true, "stopped_in" => "Chapter 3", "summary" => nil, "earlier_volumes" => [])
          expect(body["chapters"].map { [ _1["title"], _1["complete"] ] }).to eq([ [ "Chapter 1", true ], [ "Chapter 2", true ], [ "Chapter 3", false ] ])
          expect(body["highlights"].map { _1["text"] }).to eq([ "let at last" ])
          expect(body["assistant"]).to eq("available" => false, "askable" => false, "status" => "idle", "retry_at" => nil, "done" => 0, "total" => 3)
          expect(response.body).not_to match(StartedBooks::SPOILERS)
        end
      end

      response "200", "with an earlier volume, read to its end", document: false do
        schema "$ref" => "#/components/schemas/Recap"
        before do
          series = Series.for_name("The Bennets", sort_name: "Bennets")
          book.update!(series:, series_position: 2)
          finish(user, started_book(title: "Volume one", series:, series_position: 1))
        end

        run_test! do |response|
          expect(response.parsed_body["earlier_volumes"].sole).to include("title" => "Volume one", "series_position" => 1.0, "excerpt" => include(/Elizabeth married/))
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

    post "Ask the assistant to sum up what was read" do
      operationId "requestRecap"
      tags "Reading assistant"
      description "Starts the work in the background, once whatever the number of devices asking. Read `getRecap` every few seconds until " \
                  "`assistant.status` is no longer `waiting`: chapters come one by one. To sum up an earlier volume, send its id."
      produces "application/json"
      security [ { bearer: [] } ]

      response "202", "the assistant is at work" do
        schema "$ref" => "#/components/schemas/Recap"
        before { use_reading_assistant }

        run_test! do
          expect(response.parsed_body["assistant"]).to include("available" => true, "status" => "waiting", "done" => 0, "total" => 3)
          3.times { perform_enqueued_jobs } # one part of the book each
          get api_v1_book_recap_path(book), headers: { "Authorization" => "Bearer #{plaintext}" }
          expect(response.parsed_body).to include("summary" => "Mr. Bennet and his lady talk.", "assistant" => include("status" => "idle", "askable" => false, "done" => 3))
          expect(sent_to_model.join).not_to match(StartedBooks::SPOILERS)
        end
      end

      response "422", "the assistant is off, or there is nothing left to sum up" do
        schema "$ref" => "#/components/schemas/ApiError"

        run_test! { expect(AssistantRequest.count).to eq(0) }
      end

      response "422", "nothing was read", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        before do
          use_reading_assistant
          user.reading_progresses.destroy_all
        end

        run_test!
      end
    end
  end

  path "/api/v1/books/{book_id}/characters" do
    parameter name: :book_id, in: :path, schema: { type: :integer, format: :int64 }

    get "List the names met so far" do
      operationId "listCharacters"
      tags "Reading assistant"
      description "Names of people found in the pages the user has read, the most mentioned first, then those only named in earlier volumes of " \
                  "the series they finished. Found without a model: some may be missing, and any other word can be given to `getCharacter`."
      produces "application/json"
      security [ { bearer: [] } ]

      response "200", "the names" do
        schema "$ref" => "#/components/schemas/CharacterNameList"

        run_test! do |response|
          expect(response.parsed_body["data"]).to include("name" => "Mr. Darcy", "full_name" => nil, "recent" => true, "earlier_volume" => false)
          expect(response.body).not_to match(StartedBooks::SPOILERS)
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

  path "/api/v1/books/{book_id}/character" do
    parameter name: :book_id, in: :path, schema: { type: :integer, format: :int64 }
    parameter name: :name, in: :query, required: true, schema: { type: :string, maxLength: AssistantRequest::MAX_NAME_LENGTH },
              description: "A name of `listCharacters`, or any text selected in the book"
    let(:name) { "Mr Darcy" }

    get "Read who someone is" do
      operationId "getCharacter"
      tags "Reading assistant"
      description "Every passage already read that mentions this name, first appearance first, earlier volumes of the series included once finished."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :cursor, in: :query, required: false, schema: { type: :string }, description: "`meta.next_cursor` of the previous page"
      parameter name: :per_page, in: :query, required: false, schema: { type: :integer, default: 20, maximum: 100 }

      response "200", "the passages" do
        schema "$ref" => "#/components/schemas/Character"
        let(:per_page) { 1 }

        run_test! do |response|
          body = response.parsed_body
          expect(body).to include("name" => "Mr. Darcy", "description" => nil, "data" => [ include("book_id" => book.id, "chapter" => "Chapter 2", "page" => nil) ])
          expect(body.dig("data", 0, "text")).to include("danced only once")
          expect(response.body).not_to match(/eloped|married/)
        end
      end

      response "200", "a name of the pages not read yet: nothing", document: false do
        schema "$ref" => "#/components/schemas/Character"
        let(:name) { "Wickham" }

        run_test! { |response| expect(response.parsed_body).to include("data" => [], "also_written" => []) }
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

      response "422", "no letter in the name, or too long" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:name) { "…" }

        run_test!
      end
    end

    post "Ask the assistant who someone is" do
      operationId "requestCharacter"
      tags "Reading assistant"
      description "Starts the work in the background, once whatever the number of devices asking. Read `getCharacter` until `assistant.status` is " \
                  "no longer `waiting`: `description` is then one or two sentences about who this is so far. Ask again after reading further."
      produces "application/json"
      security [ { bearer: [] } ]

      response "202", "the assistant is at work" do
        schema "$ref" => "#/components/schemas/Character"
        before { use_reading_assistant({ "description" => "A proud man. He finds Lydia in London." }) }

        run_test! do
          expect(response.parsed_body).to include("description" => nil, "assistant" => include("status" => "waiting"))
          perform_enqueued_jobs
          get api_v1_book_character_path(book, name: "Mr. Darcy"), headers: { "Authorization" => "Bearer #{plaintext}" }
          expect(response.parsed_body).to include("description" => "A proud man.", "assistant" => include("status" => "idle", "askable" => true))
          expect(sent_to_model.join).not_to match(StartedBooks::SPOILERS)
        end
      end

      response "404", "unknown book, or a name the user has not met" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:name) { "Wickham" }
        before { use_reading_assistant }

        run_test! { expect(AssistantRequest.count).to eq(0) }
      end

      response "422", "the assistant is off" do
        schema "$ref" => "#/components/schemas/ApiError"

        run_test!
      end
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/MultipleMemoizedHelpers, RSpec/ScatteredSetup, RSpec/VariableName
