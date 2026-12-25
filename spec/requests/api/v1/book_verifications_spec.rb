require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 verified books", :library_roots do
  include_context "with an API token"

  let(:book) { create(:book, title: "Emma", status: "ready", metadata_sources: { "title" => "user", "authors" => "user" }) }
  let(:id) { book.id }

  path "/api/v1/books/{id}/verification" do
    get "Whether the server vouches for the details of a book" do
      operationId "getBookVerification"
      tags "Books"
      description "Admins only. The server decides, nobody sets or clears it: it is checked again after an edit, a lookup, a review or a write into the file, " \
                  "in the background, so read it again a little later. It changes without a change of the book's `updated_at`. `filterBooks` with `review` lists these books."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }

      response "200", "the state of the book" do
        schema "$ref" => "#/components/schemas/BookVerification"
        before { book.update_columns(verified_at: Time.utc(2026, 12, 24, 8)) }

        run_test! do |response|
          expect(response.parsed_body).to eq("book_id" => id, "verified" => true, "verified_at" => "2026-12-24T08:00:00.000Z", "needs_review" => false)
        end
      end

      response "200", "a book whose details are a guess", document: false do
        schema "$ref" => "#/components/schemas/BookVerification"
        before { book.update_columns(metadata_sources: { "title" => "path" }) }

        run_test! { |response| expect(response.parsed_body).to eq("book_id" => id, "verified" => false, "verified_at" => nil, "needs_review" => true) }
      end

      it_behaves_like "an admin operation"

      response "404", "unknown or removed book" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test!
      end
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/VariableName
