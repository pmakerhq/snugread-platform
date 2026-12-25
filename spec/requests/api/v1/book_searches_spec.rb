require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/MultipleMemoizedHelpers, RSpec/ScatteredSetup, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 search in the books", :library_roots do
  include_context "with an API token"

  let(:user) { create(:user) }

  path "/api/v1/books/search" do
    get "Search the details and the text of every book" do
      operationId "searchBooks"
      tags "Books"
      description "The search page of the web: books that have every word of `q` in their title, authors, series, description, subjects or text, best first. The last word can be the beginning of one; " \
                  "words between double quotes are looked for as they are, in order. Accents and case do not count. `listClosestBooks` is for a description.\n\n" \
                  "The books are the same for everyone. The passages are only those of pages the user has read, as in the search inside an open book: ask before sending `whole=true`, which can tell the end of a story. " \
                  "The section being read counts up to the page on screen, and only when the position comes from the web reader. Limited to 60 requests per minute."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :q, in: :query, required: true, schema: { type: :string, maxLength: Api::V1::ClosestBooksController::MAX_LENGTH }, description: "Without any letter or digit, nothing is found"
      parameter name: :whole, in: :query, required: false, schema: { type: :boolean }, description: "Also give passages of pages the user has not read. Default false"
      parameter name: :cursor, in: :query, type: :string, required: false, description: "Opaque, from meta.next_cursor"
      parameter name: :per_page, in: :query, type: :integer, required: false, description: "Default 20, clamped to 1..50"
      let(:q) { "darcy danced" }
      let(:whole) { nil }
      let(:cursor) { nil }
      let(:per_page) { nil }
      let!(:novel) { started_book }

      response "200", "a page of books" do
        schema "$ref" => "#/components/schemas/BookSearchPage"
        before { read_until(user, novel, 2) }

        run_test! do |response|
          result = response.parsed_body["data"].sole
          expect(result["book"]).to include("id" => novel.id, "title" => "Pride and Prejudice")
          expect(result["passages"].first).to match(
            "href" => "OEBPS/c1.xhtml", "type" => "application/xhtml+xml", "title" => "Chapter 2",
            "locations" => { "progression" => be_between(0, 0.1), "totalProgression" => be_between(0.2, 0.7) },
            "text" => { "before" => "Mr. ", "highlight" => "Darcy danced", "after" => a_string_starting_with(" only once with Mrs. Hurst.") }
          )
          expect(response.parsed_body["meta"]).to eq("next_cursor" => nil, "per_page" => 20)
        end
      end

      response "200", "nothing of pages the user has not read", document: false do
        schema "$ref" => "#/components/schemas/BookSearchPage"
        let(:q) { "darcy" }
        before { read_until(user, novel, 1, 1) }

        run_test! do |response|
          expect(response.parsed_body["data"].sole["passages"].map { it.dig("text", "highlight") }).to eq([ "Darcy" ])
          expect(response.body).not_to match(StartedBooks::SPOILERS)
          expect(response.body).not_to include("cordial")
        end
      end

      response "200", "the whole book when asked", document: false do
        schema "$ref" => "#/components/schemas/BookSearchPage"
        let(:q) { "eloped wickham" }
        let(:whole) { true }

        run_test! do |response|
          expect(response.parsed_body["data"].sole["passages"].first).to include("title" => "Chapter 3", "text" => a_hash_including("before" => "Lydia ", "highlight" => "eloped"))
        end
      end

      response "200", "no passage for a book that was not opened", document: false do
        schema "$ref" => "#/components/schemas/BookSearchPage"
        let(:q) { "wickham" }

        run_test! { |response| expect(response.parsed_body["data"].sole).to include("passages" => []) }
      end

      response "200", "no removed or unreadable book, and nothing for a query without words", document: false do
        schema "$ref" => "#/components/schemas/BookSearchPage"
        before { novel.update_columns(removed_at: Time.current) }

        run_test! do |response|
          expect(response.parsed_body["data"]).to be_empty
          novel.update_columns(removed_at: nil)
          [ '"', "*", "-", "NEAR(", '""', "'; DROP TABLE books;--" ].each do |q|
            get "/api/v1/books/search", params: { q: }, headers: { "Authorization" => self.Authorization }
            expect(response.parsed_body).to eq("data" => [], "meta" => { "next_cursor" => nil, "per_page" => 20 }), q
          end
        end
      end

      response "200", "page by page", document: false do
        schema "$ref" => "#/components/schemas/BookSearchPage"
        let(:q) { "pride" }
        let(:per_page) { 1 }
        before { started_book(title: "Pride again") }

        run_test! do |response|
          first = response.parsed_body
          get "/api/v1/books/search", params: { q:, per_page:, cursor: first.dig("meta", "next_cursor") }, headers: { "Authorization" => self.Authorization }
          expect([ first, self.response.parsed_body ].flat_map { it["data"].map { |result| result.dig("book", "title") } }).to contain_exactly("Pride and Prejudice", "Pride again")
        end
      end

      response "400", "missing `q`" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:q) { nil }

        run_test!
      end

      response "422", "`q` is too long, `whole` is not a boolean, or invalid cursor" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:q) { "a" * 501 }

        run_test!
      end

      response "422", "`whole` is neither true nor false", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:q) { "wickham" }
        let(:whole) { "no" }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "details").keys).to eq([ "whole" ])
          %w[ whole[]=true whole[a]=true whole=foo ].each do |whole|
            get "/api/v1/books/search?q=wickham&#{whole}", headers: { "Authorization" => self.Authorization }
            expect(self.response).to have_http_status(:unprocessable_content), whole
          end
          { "1" => 1, "0" => 0, "false" => 0, "" => 0 }.each do |value, count|
            get "/api/v1/books/search", params: { q:, whole: value }, headers: { "Authorization" => self.Authorization }
            expect(self.response.parsed_body["data"].sole["passages"].size).to eq(count), value
          end
        end
      end

      response "429", "rate limited (60 per minute)" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { allow(Api::V1::BookSearchesController.cache_store).to receive(:increment).and_return(61) }

        run_test! { |response| expect(response.parsed_body.dig("error", "code")).to eq("rate_limited") }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/MultipleMemoizedHelpers, RSpec/ScatteredSetup, RSpec/VariableName
