require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/MultipleMemoizedHelpers, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 bulk operations", :backup_root, :library_roots do
  let(:user) { create(:user, :admin) }
  let(:plaintext) { ApiToken.generate(user: user, name: "spec").last }
  let(:Authorization) { "Bearer #{plaintext}" }
  let(:library) { create(:library) }
  let(:external) { create(:library, kind: :external, path: external_root.join("ro").tap(&:mkpath).to_s) }
  let(:books) { create_list(:book, 2, library: library, status: "ready") }

  path "/api/v1/bulk_operations" do
    post "Start an operation on several books" do
      operationId "startBulkOperation"
      tags "Bulk operations"
      description <<~TEXT
        Runs in the background, book by book: read the operation again until its `status` is `completed` or `failed`. Every operation but `add_to_collection` is for admins.
        `identify` asks the AI and puts its answers in the review queue. `move_to_library` moves the files into the folder of another library: both must be writable, and the books keep their id and reading data. `remove_from_library` moves files to the trash, except in a read-only library. Rate limited to 20 per minute.
      TEXT
      consumes "application/json"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/BulkOperationCreate" }
      let(:payload) { { operation: "set_series", series_name: "Emma", number: true, tags: [ "ignored" ], book_ids: [ *books.map(&:id), 0 ] } }

      response "202", "the pending operation" do
        schema "$ref" => "#/components/schemas/BulkOperation"

        run_test! do |response|
          operation = BulkOperation.sole
          expect(response.parsed_body).to include("id" => operation.id, "operation" => "set_series", "status" => "pending", "book_count" => 2, "failures" => [])
          expect(operation).to have_attributes(user: user, params: { "series_name" => "Emma", "number" => "1" })

          BulkOperationJob.perform_now(operation)
          expect(books.map { _1.reload.series_position }).to eq([ 1, 2 ])
        end
      end

      response "202", "lists are applied item by item", document: false do
        schema "$ref" => "#/components/schemas/BulkOperation"
        let(:payload) { { operation: "set_authors", authors: [ "Jane Austen", "Ada Lovelace" ], book_ids: [ books.first.id ] } }

        run_test! do
          BulkOperationJob.perform_now(BulkOperation.sole)
          expect(books.first.authors.reload.map(&:name)).to eq([ "Jane Austen", "Ada Lovelace" ])
        end
      end

      response "202", "a member files books into their own collection", document: false do
        schema "$ref" => "#/components/schemas/BulkOperation"
        let(:user) { create(:user) }
        let(:collection) { create(:collection, user: user) }
        let(:payload) { { operation: "add_to_collection", collection_id: collection.id, book_ids: books.map(&:id) } }

        run_test! do
          BulkOperationJob.perform_now(BulkOperation.sole)
          expect(collection.books).to match_array(books)
        end
      end

      it_behaves_like "an admin operation"

      response "404", "someone else's collection" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { operation: "add_to_collection", collection_id: create(:collection).id, book_ids: books.map(&:id) } }

        run_test! { expect(BulkOperation.count).to eq(0) }
      end

      response "422", "unknown operation, missing field, no book or more than 100" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { operation: "set_series", series_name: nil, book_ids: books.map(&:id) } }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "details")).to eq("series_name" => [ "is required" ])
          expect(BulkOperation.count).to eq(0)
        end
      end

      response "422", "unknown operation and no book", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { operation: "explode", book_ids: [] } }

        run_test! { |response| expect(response.parsed_body.dig("error", "details").keys).to contain_exactly("operation", "book_ids") }
      end

      response "429", "rate limited (20 per minute)" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { allow(Api::V1::BulkOperationsController.cache_store).to receive(:increment).and_return(21) }

        run_test!
      end
    end
  end

  path "/api/v1/bulk_operations/{id}" do
    get "Follow a bulk operation" do
      operationId "getBulkOperation"
      tags "Bulk operations"
      description "The user's own operations, kept for 30 days."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }
      let(:owner) { user }
      let(:id) do
        owner.bulk_operations.create!(action: "set_language", book_ids: [ 1, 2 ], status: "completed", succeeded_count: 1, failed_count: 1, finished_at: Time.current,
                                      failures: [ { book_id: 2, title: "Emma", error: "This book no longer exists." } ]).id
      end

      response "200", "the operation" do
        schema "$ref" => "#/components/schemas/BulkOperation"

        run_test! do |response|
          expect(response.parsed_body).to include("status" => "completed", "book_count" => 2, "succeeded_count" => 1, "failed_count" => 1,
                                                  "failures" => [ { "book_id" => 2, "title" => "Emma", "error" => "This book no longer exists." } ])
        end
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown, or another user's" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:owner) { create(:user, :admin) }

        run_test!
      end
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/MultipleMemoizedHelpers, RSpec/VariableName
