require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/MultipleMemoizedHelpers, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 returning highlights" do
  let(:user) { create(:user) }
  let(:plaintext) { ApiToken.generate(user: user, name: "spec").last }
  let(:Authorization) { "Bearer #{plaintext}" }
  let(:headers) { { "Authorization" => "Bearer #{plaintext}" } }
  let(:book) { create(:book, status: "ready") }
  let!(:highlights) do
    create(:reading_progress, user: user, book: book, percentage: 0.5)
    create_list(:annotation, 4, user: user, book: book, created_at: 1.month.ago)
  end

  path "/api/v1/returning_highlights" do
    get "The highlights that come back today" do
      operationId "listReturningHighlights"
      tags "Highlights"
      description "At most three past highlights of the current user, the same ones all day and on every device, without those answered " \
                  "already. Often empty: show nothing then. Never a passage ahead of the reading position."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :time_zone, in: :query, type: :string, required: false, description: "IANA name, such as Europe/Paris: where the day begins. Default the server's, UTC"
      let(:time_zone) { nil }

      response "200", "today's highlights" do
        schema "$ref" => "#/components/schemas/ReturningHighlights"

        run_test! do |response|
          shown = response.parsed_body["data"].pluck("id")
          expect(shown.size).to eq(3)
          expect(highlights.map(&:id)).to include(*shown)
        end

        it "gives those of the home page" do
          get "/api/v1/returning_highlights", headers: headers
          shown = response.parsed_body["data"].pluck("id")
          sign_in_as(user)
          get library_path(book.library.slug)
          expect(response.body.scan(/id="returning_(\d+)"/).flatten.map(&:to_i)).to eq(shown)
        end
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "422", "unknown time zone" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:time_zone) { "Nowhere/Land" }

        run_test! { |response| expect(response.parsed_body.dig("error", "details")).to eq("time_zone" => [ "is invalid" ]) }
      end
    end
  end

  {
    "keep" => [ "Show a highlight again later", "keepReturningHighlight", "Two weeks after it was shown, then twice as long each time, up to a year.", { "dismissed" => false } ],
    "dismiss" => [ "Never show a highlight again", "dismissReturningHighlight", "The highlight itself stays.", { "due_on" => nil, "dismissed" => true } ],
    "restore" => [ "Undo a dismissal", "restoreReturningHighlight", "It can come back again.", { "due_on" => nil, "dismissed" => false } ]
  }.each do |action, (summary, operation, text, result)|
    path "/api/v1/returning_highlights/{id}/#{action}" do
      patch summary do
        operationId operation
        tags "Highlights"
        description text
        produces "application/json"
        security [ { bearer: [] } ]
        parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }, description: "Id of the highlight"
        let(:id) { create(:highlight_return, annotation: highlights.first).annotation_id }

        response "200", "what happens next" do
          schema "$ref" => "#/components/schemas/HighlightReturn"

          run_test! do |response|
            expect(response.parsed_body).to include("highlight_id" => highlights.first.id, **result)
            expect(response.parsed_body["due_on"]).to eq((Date.current + 14).iso8601) if action == "keep"
          end
        end

        response "401", "missing or invalid token" do
          schema "$ref" => "#/components/schemas/ApiError"
          let(:Authorization) { "Bearer nope" }

          run_test!
        end

        response "404", "a highlight that never came back, or of another user" do
          schema "$ref" => "#/components/schemas/ApiError"
          let(:id) { create(:highlight_return).annotation_id }

          run_test!
        end
      end
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/MultipleMemoizedHelpers, RSpec/VariableName
