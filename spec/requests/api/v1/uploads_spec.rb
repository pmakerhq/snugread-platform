require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/MultipleMemoizedHelpers, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 uploads", :library_roots do
  let(:plaintext) { ApiToken.generate(user: create(:user), name: "spec").last }
  let(:Authorization) { "Bearer #{plaintext}" }
  let(:library) { create(:library, name: "Novels") }
  let(:dir) { Pathname(Dir.mktmpdir("snugread-upload")) }

  after { FileUtils.rm_rf(dir) }

  path "/api/v1/libraries/{library_id}/uploads" do
    post "Upload a book file" do
      operationId "uploadBook"
      tags "Libraries"
      description <<~TEXT
        One file per request, into a managed library (an external library is a 404): EPUB, PDF, CBZ, CBR, MOBI or AZW3, recognized by content.
        A new book is `pending` until its file is analyzed: read it again until its `status` is `ready` or `failed`.
        A file already in SnugRead is a 200 with the existing book, so an upload can safely be sent again. Rate limited to 120 per minute.
      TEXT
      consumes "multipart/form-data"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :library_id, in: :path, schema: { type: :integer, format: :int64 }
      parameter name: :file, in: :formData, required: true,
                schema: { type: :object, required: [ "file" ], properties: { file: { type: :string, format: :binary } } }
      let(:library_id) { library.id }
      let(:file) do
        sample_books.epub(dir.join("emma.epub"), title: "Emma", author: "Jane Austen")
        Rack::Test::UploadedFile.new(dir.join("emma.epub"), "application/epub+zip")
      end

      response "201", "the file is stored" do
        schema "$ref" => "#/components/schemas/UploadResult"

        run_test! do |response|
          book = library.books.sole
          expect(response.parsed_body).to include("status" => "created", "message" => "Added")
          expect(response.parsed_body["book"]).to include("id" => book.id, "status" => "pending", "title" => "emma")
          expect(BookAnalysisJob).to have_been_enqueued.with(book)
        end
      end

      response "200", "the file is a duplicate; the book already there" do
        schema "$ref" => "#/components/schemas/UploadResult"
        let!(:existing) { BookUpload.new(library: library, file: file).call.book }

        run_test! do |response|
          expect(response.parsed_body).to include("status" => "duplicate", "message" => "Already in Novels: emma")
          expect(response.parsed_body.dig("book", "id")).to eq(existing.id)
          expect(Book.count).to eq(1)
        end
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test! { expect(Book.count).to eq(0) }
      end

      response "404", "unknown or external library" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:library_id) { create(:library, kind: :external, path: external_root.join("ro").tap(&:mkpath).to_s).id }

        run_test! { expect(external_root.join("ro").children).to be_empty }
      end

      response "422", "not a supported book file, empty or too large" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:file) { Rack::Test::UploadedFile.new(dir.join("fake.epub").tap { _1.write("nope") }, "application/epub+zip") }

        run_test! do |response|
          expect(response.parsed_body["error"]).to eq("code" => "invalid_file", "message" => "Not a supported book file")
          expect(Book.count).to eq(0)
        end
      end

      response "422", "no file", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:file) { "a string" }

        run_test! { |response| expect(response.parsed_body.dig("error", "code")).to eq("invalid_file") }
      end

      response "429", "rate limited (120 per minute)" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { allow(Api::V1::UploadsController.cache_store).to receive(:increment).and_return(121) }

        run_test!
      end
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/MultipleMemoizedHelpers, RSpec/VariableName
