require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/MultipleMemoizedHelpers, RSpec/ScatteredSetup, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 shared notes", :library_roots do
  let(:user) { create(:user, name: "Ana") }
  let(:plaintext) { ApiToken.generate(user: user, name: "spec").last }
  let(:Authorization) { "Bearer #{plaintext}" }
  let(:headers) { { "Authorization" => "Bearer #{plaintext}" } }
  let(:camille) { create(:user, name: "Camille") }
  let(:book) { novel(create(:library)) }
  let(:book_id) { book.id }
  let!(:note) { note_on(camille, book, "two", "Delta", note: "Look at this") }

  path "/api/v1/books/{book_id}/shared_notes" do
    get "List the notes other readers shared, as far as the user has read" do
      operationId "listSharedNotes"
      tags "Reading together"
      description "In reading order, and complete each time: replace what you had, so that a note its author withdrew disappears. " \
                  "Nothing says that other notes wait further on. Do not keep them on the device."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :book_id, in: :path, type: :integer

      response "200", "the notes the user has read past" do
        schema "$ref" => "#/components/schemas/SharedNoteList"
        before { read_to(user, book, "three") }

        run_test! do |response|
          expect(response.parsed_body["data"].sole.except("locator")).to eq("id" => note.share_token, "author" => "Camille", "text" => "Delta", "note" => "Look at this")
          expect(response.headers["Cache-Control"]).to include("no-store")
        end
      end

      response "200", "a note further on is not hinted at", document: false do
        schema "$ref" => "#/components/schemas/SharedNoteList"
        before { read_to(user, book, "one") }

        run_test! { |response| expect(response.body).to eq('{"data":[]}') }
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

  it "stays out of the highlights, the search, the export and the progress of the other user" do
    read_to(user, book, "three")
    %w[ /highlights /highlights/search?q=Delta /highlights/export /returning_highlights /progresses /bookmarks ].each do |path|
      get "/api/v1#{path}", headers: headers
      expect(response).to have_http_status(:ok), path
      expect(response.body).not_to match(/Look at this|Camille|#{note.share_token}/), path
    end
    [ note.id, 0 ].each do |id|
      patch "/api/v1/highlights/#{id}", params: { shared: false }, headers: headers, as: :json
      expect(response).to have_http_status(:not_found)
    end
  end

  it "shares and withdraws a note of the user" do # rubocop:disable RSpec/ExampleLength
    mine = note_on(user, book, "one", "Alpha", shared: false)
    patch "/api/v1/highlights/#{mine.id}", params: { shared: true }, headers: headers, as: :json
    expect(response.parsed_body).to include("shared" => true)
    expect(response.body).not_to include(mine.reload.share_token)
    patch "/api/v1/highlights/#{mine.id}", params: { color: "blue" }, headers: headers, as: :json
    expect(response.parsed_body).to include("shared" => true)
    patch "/api/v1/highlights/#{mine.id}", params: { note: "" }, headers: headers, as: :json
    expect(response.parsed_body).to include("shared" => false)
    patch "/api/v1/highlights/#{mine.id}", params: { shared: true }, headers: headers, as: :json
    expect(response.parsed_body.dig("error", "details").keys).to eq([ "shared" ])
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/MultipleMemoizedHelpers, RSpec/ScatteredSetup, RSpec/VariableName
