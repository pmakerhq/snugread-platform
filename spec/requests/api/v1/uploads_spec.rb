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

        Send either `file`, or `upload_id` and `filename` for a file sent before in chunks. Prefer chunks: proxies often cap the size of a request (100 MB on Cloudflare).
        Chunks follow the tus 1.0.0 protocol (https://tus.io) at `/uploads`, with the same bearer token and small requests (8 MB is a good size, 50 MB at most). `upload_id` is the last segment of the `Location` tus returns.
        An unfinished upload expires after a day. When the answer to an `upload_id` got lost, ask again: the answer is the same for a day. On `upload_busy` (423, the file is still being added), ask again after a few seconds. On `upload_incomplete` (unknown, expired or unfinished), send the file again from the start.
      TEXT
      consumes "multipart/form-data"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :library_id, in: :path, schema: { type: :integer, format: :int64 }
      parameter name: :file, in: :formData, required: true,
                schema: { type: :object, properties: { file: { type: :string, format: :binary },
                                                       upload_id: { type: :string, description: "A finished tus upload, instead of file" },
                                                       filename: { type: :string, description: "Required with upload_id" } } }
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

  describe "a file sent in chunks" do
    let(:cache) { Pathname(Dir.mktmpdir("snugread-chunks")) }
    let(:bearer) { { "Authorization" => "Bearer #{plaintext}" } }
    let(:tus) { bearer.merge("Tus-Resumable" => "1.0.0") }
    let(:bytes) { dir.join("emma.epub").tap { sample_books.epub(_1, title: "Emma", author: "Jane Austen") }.binread }

    before { allow(ResumableUpload).to receive(:root).and_return(cache) }
    after { FileUtils.rm_rf(cache) }

    def add(id) = post("/api/v1/libraries/#{library.id}/uploads", params: { upload_id: id, filename: "emma.epub" }, headers: bearer, as: :json)

    it "says when another request is adding it" do
      allow(ResumableUpload).to receive(:take).and_raise(ResumableUpload::Busy)
      add("a" * 32)

      expect(response).to have_http_status(:locked)
      expect(response.parsed_body.dig("error", "code")).to eq("upload_busy")
    end

    it "is added once with the token that sent it" do
      post "/uploads", headers: tus.merge("Upload-Length" => bytes.bytesize.to_s)
      location = response.headers["Location"]
      expect(location).to match(%r{\A/uploads/\h{32}\z})
      patch location, params: bytes, headers: tus.merge("Upload-Offset" => "0", "Content-Type" => "application/offset+octet-stream")
      add(location.split("/").last)

      expect(response).to have_http_status(:created)
      expect(library.books.sole.checksum).to eq(Digest::SHA256.hexdigest(bytes))

      add("0" * 32)
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body.dig("error", "code")).to eq("upload_incomplete")
    end

    it "refuses chunks with a revoked token" do
      tus
      ApiToken.last.revoke!
      post "/uploads", headers: tus.merge("Upload-Length" => "10")

      expect(response).to have_http_status(:unauthorized)
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/MultipleMemoizedHelpers, RSpec/VariableName
