require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/MultipleMemoizedHelpers, RSpec/ScatteredSetup, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 authors", :library_roots do
  let(:user) { create(:user) }
  let(:plaintext) { ApiToken.generate(user: user, name: "spec").last }
  let(:Authorization) { "Bearer #{plaintext}" }
  let(:headers) { { "Authorization" => "Bearer #{plaintext}" } }
  let(:library) { create(:library) }
  let(:author) { Author.for_name("Emile Zola") }
  let(:saga) { Series.create!(name: "Rougon") }
  let!(:alone) { add_book("Alone") }
  let!(:volume) { add_book("Volume", series: saga, series_position: 1) }

  def add_book(title, author: self.author, **attributes)
    create(:book, library: library, title: title, sort_title: title.downcase, status: "ready", **attributes).tap do |book|
      book.book_authors.create!(author: author, role: "author")
    end
  end

  path "/api/v1/authors" do
    get "List authors" do
      operationId "listAuthors"
      tags "Authors"
      description "Authors who have books, ordered by sort name."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :cursor, in: :query, type: :string, required: false, description: "Opaque, from meta.next_cursor"
      parameter name: :per_page, in: :query, type: :integer, required: false, description: "Default 100, clamped to 1..500"
      let(:cursor) { nil }
      let(:per_page) { nil }

      response "200", "a page of authors" do
        schema "$ref" => "#/components/schemas/AuthorList"
        before do
          add_book("Emma", author: Author.for_name("Jane Austen"))
          add_book("Broken", author: Author.for_name("Nobody"), status: "failed")
        end

        run_test! do |response|
          expect(response.parsed_body["data"].pluck("name")).to eq([ "Jane Austen", "Emile Zola" ])
          expect(response.parsed_body["data"].last).to eq("id" => author.id, "name" => "Emile Zola", "sort_name" => author.sort_name, "books_count" => 2)
        end
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "422", "invalid cursor" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:cursor) { "tampered" }

        run_test! { |response| expect(response.parsed_body.dig("error", "code")).to eq("invalid_cursor") }
      end
    end
  end

  path "/api/v1/authors/{id}" do
    get "Show an author" do
      operationId "getAuthor"
      tags "Authors"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }
      let(:id) { author.id }

      response "200", "the author" do
        schema "$ref" => "#/components/schemas/Author"

        run_test! { |response| expect(response.parsed_body).to include("id" => author.id, "books_count" => 2) }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown, or without any book to browse" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test! do
          author.books.update_all(status: "missing")
          get "/api/v1/authors/#{author.id}", headers: headers
          expect(response).to have_http_status(:not_found)
        end
      end
    end
  end

  path "/api/v1/authors/{id}/books" do
    get "List the books of an author" do
      operationId "listAuthorBooks"
      tags "Authors"
      description "Whatever the role. Grouped by series in volume order, then standalone books by title."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }
      let(:id) { author.id }
      parameter name: :status, in: :query, schema: { "$ref" => "#/components/schemas/ReadStatusFilter" }, required: false
      let(:status) { nil }
      parameter name: :cursor, in: :query, type: :string, required: false, description: "Opaque, from meta.next_cursor"
      parameter name: :per_page, in: :query, type: :integer, required: false, description: "Default 100, clamped to 1..500"
      let(:cursor) { nil }
      let(:per_page) { nil }

      response "200", "a page of books" do
        schema "$ref" => "#/components/schemas/BookPage"
        before { add_book("Other", author: Author.for_name("Jane Austen")) }

        run_test! { |response| expect(response.parsed_body["data"].pluck("title")).to eq(%w[ Volume Alone ]) }

        it "filters by the user's read status" do
          create(:read_status, user: user, book: alone, status: "reading")
          get "/api/v1/authors/#{author.id}/books", params: { status: "none" }, headers: headers
          expect(response.parsed_body["data"].pluck("id")).to eq([ volume.id ])
        end
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown author" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test!
      end

      response "422", "invalid status or cursor" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:status) { "burnt" }

        run_test! do
          expect(response.parsed_body.dig("error", "details")).to eq("status" => [ "is invalid" ])
          get request.path, params: { cursor: "0" }, headers: headers
          expect(response.parsed_body.dig("error", "code")).to eq("invalid_cursor")
        end
      end
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/MultipleMemoizedHelpers, RSpec/ScatteredSetup, RSpec/VariableName
