require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/MultipleMemoizedHelpers, RSpec/ScatteredSetup, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 book filter", :library_roots do
  let(:user) { create(:user) }
  let(:plaintext) { ApiToken.generate(user: user, name: "spec").last }
  let(:Authorization) { "Bearer #{plaintext}" }
  let(:headers) { { "Authorization" => "Bearer #{plaintext}" } }
  let!(:zorro) { create(:book, title: "Zorro", sort_title: "zorro", language: "en", format: "pdf", status: "ready") }
  let!(:emma) { create(:book, title: "Emma", sort_title: "emma", language: "fr", format: "epub", status: "ready") }

  path "/api/v1/books/filter" do
    get "Filter and sort books" do
      operationId "filterBooks"
      tags "Books"
      description "The criteria and sorts of the web book list. Failed books are listed unless `status` is given. Use listBooks to sync a library."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :"library_ids[]", in: :query, schema: { type: :array, items: { type: :integer, format: :int64 } }, required: false
      parameter name: :author_id, in: :query, schema: { type: :integer, format: :int64 }, required: false
      parameter name: :series_id, in: :query, schema: { type: :integer, format: :int64 }, required: false
      parameter name: :tag_id, in: :query, schema: { type: :integer, format: :int64 }, required: false
      parameter name: :language, in: :query, schema: { type: :string, maxLength: 20 }, required: false
      parameter name: :"formats[]", in: :query, schema: { type: :array, items: { "$ref" => "#/components/schemas/BookFormat" } }, required: false
      parameter name: :length, in: :query, schema: { "$ref" => "#/components/schemas/BookLength" }, required: false
      parameter name: :status, in: :query, schema: { "$ref" => "#/components/schemas/ReadStatusFilter" }, required: false
      parameter name: :has_cover, in: :query, schema: { type: :boolean }, required: false
      parameter name: :added_since, in: :query, schema: { type: :string, format: :date }, required: false
      parameter name: :added_until, in: :query, schema: { type: :string, format: :date }, required: false, description: "Inclusive"
      parameter name: :published_from, in: :query, schema: { type: :integer, minimum: 1, maximum: 9999 }, required: false, description: "Publication year, inclusive"
      parameter name: :published_to, in: :query, schema: { type: :integer, minimum: 1, maximum: 9999 }, required: false, description: "Publication year, inclusive"
      parameter name: :sort, in: :query, schema: { "$ref" => "#/components/schemas/BookSort" }, required: false, description: "Default title"
      parameter name: :direction, in: :query, schema: { "$ref" => "#/components/schemas/SortDirection" }, required: false, description: "Default asc, desc for the added sort"
      let(:"library_ids[]") { nil }
      let(:author_id) { nil }
      let(:series_id) { nil }
      let(:tag_id) { nil }
      let(:language) { nil }
      let(:"formats[]") { nil }
      let(:length) { nil }
      let(:status) { nil }
      let(:has_cover) { nil }
      let(:added_since) { nil }
      let(:added_until) { nil }
      let(:published_from) { nil }
      let(:published_to) { nil }
      let(:sort) { nil }
      let(:direction) { nil }
      parameter name: :review, in: :query, schema: { "$ref" => "#/components/schemas/BookReviewState" }, required: false, description: "Admins only: the books whose details need a look, or the verified ones"
      let(:review) { nil }
      parameter name: :cursor, in: :query, type: :string, required: false, description: "Opaque, from meta.next_cursor"
      parameter name: :per_page, in: :query, type: :integer, required: false, description: "Default 100, clamped to 1..500"
      let(:cursor) { nil }
      let(:per_page) { nil }

      response "200", "a page of books" do
        schema "$ref" => "#/components/schemas/BookPage"
        let(:"formats[]") { %w[ epub cbz ] }
        let(:language) { "fr" }

        run_test! { |response| expect(response.parsed_body["data"].pluck("id")).to eq([ emma.id ]) }
      end

      response "200", "the verified books, for an admin", document: false do
        schema "$ref" => "#/components/schemas/BookPage"
        let(:user) { create(:user, :admin) }
        let(:review) { "verified" }
        before { emma.update_columns(verified_at: Time.current) }

        run_test! { |response| expect(response.parsed_body["data"].pluck("id")).to eq([ emma.id ]) }
      end

      response "403", "`review` without being an admin" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:review) { "verified" }

        run_test!
      end

      response "422", "an unknown review state", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:user) { create(:user, :admin) }
        let(:review) { "destroy_all" }

        run_test! { |response| expect(response.parsed_body.dig("error", "details").keys).to eq([ "review" ]) }
      end

      response "200", "every criterion matches the web filter", document: false do
        schema "$ref" => "#/components/schemas/BookPage"

        run_test! do
          create(:read_status, user: user, book: emma, status: "read")
          emma.update_columns(estimated_reading_minutes: 60)
          [ {}, { status: "read" }, { length: "short" }, { has_cover: false }, { has_cover: true }, { added_since: Date.tomorrow.iso8601 },
            { library_ids: [ zorro.library_id ] }, { author_id: 0 }, { series_id: 0 }, { tag_id: 0 },
            { added_until: Date.yesterday.iso8601 }, { published_from: 1800 }, { published_to: 1900 }, { sort: "author", direction: "desc" },
            *BookFilter::SORTS.map { |sort| { sort: sort } } ].each do |criteria|
            get "/api/v1/books/filter", params: criteria, headers: headers
            expect(response.parsed_body["data"].pluck("id")).to eq(BookFilter.new(criteria).to_relation(user).map(&:id)), criteria.inspect
          end
        end

        it "pages through a sort exactly once" do
          create_list(:book, 3, title: "Same", sort_title: "same", status: "ready")
          seen = []
          cursor = nil
          loop do
            get "/api/v1/books/filter", params: { per_page: 2, cursor: cursor }.compact, headers: headers
            seen += response.parsed_body["data"].pluck("id")
            break unless (cursor = response.parsed_body.dig("meta", "next_cursor"))
          end
          expect(seen).to eq(BookFilter.new.to_relation(user).map(&:id))
        end
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "422", "invalid criterion or cursor" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:sort) { "drop_table" }

        run_test! do
          expect(response.parsed_body.dig("error", "details")).to eq("sort" => [ "is invalid" ])
          get "/api/v1/books/filter", params: { cursor: "tampered" }, headers: headers
          expect(response.parsed_body.dig("error", "code")).to eq("invalid_cursor")
        end
      end
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/MultipleMemoizedHelpers, RSpec/ScatteredSetup, RSpec/VariableName
