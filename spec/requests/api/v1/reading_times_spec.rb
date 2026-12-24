require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/MultipleMemoizedHelpers, RSpec/ScatteredSetup, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 reading time", :library_roots do
  let(:user) { create(:user) }
  let(:plaintext) { ApiToken.generate(user: user, name: "spec").last }
  let(:Authorization) { "Bearer #{plaintext}" }
  # 100 minutes at the average pace.
  let(:book) { create(:book, status: "ready", word_count: 25_000) }
  let(:book_id) { book.id }

  path "/api/v1/books/{book_id}/reading_time" do
    parameter name: :book_id, in: :path, schema: { type: :integer, format: :int64 }

    get "How long a book takes the user" do
      operationId "getReadingTime"
      tags "Progress"
      description "The whole book at the pace measured on the user's latest sessions, or at an average pace until enough was read."
      produces "application/json"
      security [ { bearer: [] } ]

      response "200", "the time" do
        schema "$ref" => "#/components/schemas/ReadingTime"
        before { create(:reading_session, user:, book:, progress_delta: 0.2, started_at: 5.hours.ago, ended_at: 5.hours.ago + 40.minutes) }

        run_test! { |response| expect(response.parsed_body).to eq("book_id" => book.id, "minutes" => 200, "measured" => true) }
      end

      response "200", "another user's pace is not used", document: false do
        schema "$ref" => "#/components/schemas/ReadingTime"
        before { create(:reading_session, book:, progress_delta: 0.2, started_at: 5.hours.ago, ended_at: 5.hours.ago + 40.minutes) }

        run_test! { |response| expect(response.parsed_body).to include("minutes" => 100, "measured" => false) }
      end

      response "200", "a book of unknown length", document: false do
        schema "$ref" => "#/components/schemas/ReadingTime"
        let(:book) { create(:book, status: "ready", word_count: nil, page_count: nil) }

        run_test! { |response| expect(response.parsed_body).to include("minutes" => nil, "measured" => false) }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown or removed book" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:book_id) { 0 }

        run_test!
      end
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/MultipleMemoizedHelpers, RSpec/ScatteredSetup, RSpec/VariableName
