require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/MultipleMemoizedHelpers, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 problem files", :backup_root, :library_roots do
  let(:user) { create(:user, :admin) }
  let(:plaintext) { ApiToken.generate(user: user, name: "spec").last }
  let(:Authorization) { "Bearer #{plaintext}" }
  let(:library) { create(:library) }
  let(:external) { create(:library, kind: :external, path: external_root.join("ro").tap(&:mkpath).to_s) }
  let!(:book) { create(:book, library: library, relative_path: "bad.epub", status: "failed", error_message: "Zip::Error: truncated") }
  let(:id) { book.id }

  path "/api/v1/problem_files" do
    get "List files that could not be read" do
      operationId "listProblemFiles"
      tags "Problem files"
      description "Admins only. Last failed first."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :library_id, in: :query, schema: { type: :integer, format: :int64 }, required: false
      parameter name: :cursor, in: :query, type: :string, required: false, description: "Opaque, from meta.next_cursor"
      parameter name: :per_page, in: :query, type: :integer, required: false, description: "Default 100, clamped to 1..500"

      response "200", "a page of problem files" do
        schema "$ref" => "#/components/schemas/ProblemFileList"
        let!(:pdf) { create(:book, library: library, relative_path: "bad.pdf", format: "pdf", status: "failed", error_message: Book::PDF_MALFORMED) }

        before { create(:book, library: library, status: "ready") }

        run_test! do |response|
          files = response.parsed_body["data"].index_by { _1["id"] }
          expect(files.keys).to contain_exactly(id, pdf.id)
          expect(files[id]).to include("relative_path" => "bad.epub", "detail" => "Zip::Error: truncated", "reason_code" => nil, "repairable" => false)
          expect(files[pdf.id]).to include("detail" => nil, "repairable" => true, "reason" => /damaged/, "reason_code" => "pdf_malformed")
          expect(files.values.pluck("repairing")).to eq([ false, false ])
          expect(response.body).not_to include(library.path)
        end
      end

      response "200", "a PDF being repaired", document: false do
        schema "$ref" => "#/components/schemas/ProblemFileList"
        before { create(:book, library: library, relative_path: "bad.pdf", format: "pdf", status: "failed", error_message: Book::PDF_MALFORMED).track(:repairing) }

        run_test! { |response| expect(response.parsed_body["data"].to_h { _1.values_at("relative_path", "repairing") }).to eq("bad.pdf" => true, "bad.epub" => false) }
      end

      response "200", "one library", document: false do
        schema "$ref" => "#/components/schemas/ProblemFileList"
        let(:library_id) { external.id }

        run_test! { |response| expect(response.parsed_body["data"]).to be_empty }
      end

      it_behaves_like "an admin operation"

      response "404", "unknown library" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:library_id) { 0 }

        run_test!
      end

      response "422", "invalid cursor" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:cursor) { "tampered" }

        run_test! { |response| expect(response.parsed_body.dig("error", "code")).to eq("invalid_cursor") }
      end
    end
  end

  path "/api/v1/problem_files/{id}/retry" do
    post "Read a file again" do
      operationId "retryProblemFile"
      tags "Problem files"
      description "Admins only. The book is `pending` until its file is read: read it again until its `status` is `ready` or `failed`. A book already queued is not queued twice."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }

      response "202", "the queued book" do
        schema "$ref" => "#/components/schemas/Book"

        run_test! do |response|
          expect(response.parsed_body["status"]).to eq("pending")
          expect(BookAnalysisJob).to have_been_enqueued.with(book).once
        end
      end

      response "202", "a book without problem is not queued", document: false do
        schema "$ref" => "#/components/schemas/Book"
        before { book.update!(status: "ready") }

        run_test! do |response|
          expect(response.parsed_body["status"]).to eq("ready")
          expect(BookAnalysisJob).not_to have_been_enqueued
        end
      end

      it_behaves_like "an admin operation"

      response "404", "unknown id" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test!
      end
    end
  end

  path "/api/v1/problem_files/retry_all" do
    post "Read every problem file again" do
      operationId "retryAllProblemFiles"
      tags "Problem files"
      description "Admins only. The problem files list empties at once; files that fail again come back to it. Rate limited to 5 per minute."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :library_id, in: :query, schema: { type: :integer, format: :int64 }, required: false

      response "202", "queued" do
        schema "$ref" => "#/components/schemas/QueuedCount"
        let!(:other) { create(:book, library: external, status: "failed") }

        run_test! do |response|
          expect(response.parsed_body).to eq("queued_count" => 2)
          expect([ book, other ].map { _1.reload.status }).to all(eq("pending"))
        end
      end

      response "202", "one library", document: false do
        schema "$ref" => "#/components/schemas/QueuedCount"
        let(:library_id) { library.id }
        let!(:other) { create(:book, library: external, status: "failed") }

        run_test! do |response|
          expect(response.parsed_body).to eq("queued_count" => 1)
          expect(other.reload).to be_failed
        end
      end

      it_behaves_like "an admin operation"

      response "404", "unknown library" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:library_id) { 0 }

        run_test! { expect(book.reload).to be_failed }
      end

      response "429", "rate limited (5 per minute)" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { allow(Api::V1::ProblemFilesController.cache_store).to receive(:increment).and_return(6) }

        run_test!
      end
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/MultipleMemoizedHelpers, RSpec/VariableName
