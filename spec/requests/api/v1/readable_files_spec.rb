require "swagger_helper"
# rubocop:disable RSpec/ScatteredSetup, RSpec/MultipleMemoizedHelpers, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 readable files", :library_roots do
  let(:plaintext) { ApiToken.generate(user: create(:user), name: "spec").last }
  let(:Authorization) { "Bearer #{plaintext}" }
  let(:headers) { { "Authorization" => "Bearer #{plaintext}" } }
  let(:library) { create(:library) }
  let(:book) { add_book("comic.cbr") { build_cbr(_1) } }
  let(:book_id) { book.id }
  let(:cache) { Pathname(Dir.mktmpdir("readable-cache")) }

  before do
    allow(ReadableFile).to receive(:cache_root).and_return(cache.join("readable"))
    allow(Comics::Archive).to receive(:cache_root).and_return(cache.join("comics"))
  end

  after { FileUtils.rm_rf(cache) }

  def add_book(name, title: "Moonbase")
    path = Pathname(library.path).join(name)
    yield path
    create(:book, library:, relative_path: name, format: BookFormat.from_extension(name), title:, status: "ready",
                  file_size: path.size, checksum: Digest::SHA256.file(path).hexdigest)
  end

  def convert(record = book)
    ReadableFile.request_for(record)
    ReadableFileJob.perform_now(record)
  end

  path "/api/v1/books/{book_id}/readable_file" do
    parameter name: :book_id, in: :path, schema: { type: :integer, format: :int64 }

    get "State of the file to read" do
      operationId "getReadableFile"
      tags "Books"
      description <<~TEXT
        The file of a book in a format native clients open. EPUB, PDF and CBZ books are always `ready`: it is the original file.
        CBR books are converted to CBZ, MOBI and AZW3 books to EPUB, once asked for with `requestReadableFile`.
        Converted files are a cache: a file not downloaded for a while is deleted and its state is `not_converted` again. A file
        converted again may have another `checksum`; compare `source_checksum` to know whether the book itself changed.
      TEXT
      produces "application/json"
      security [ { bearer: [] } ]

      response "200", "the state of the file" do
        schema "$ref" => "#/components/schemas/ReadableFile"

        run_test! do |response|
          expect(response.parsed_body).to eq("book_id" => book.id, "status" => "not_converted", "format" => "cbz", "source_checksum" => book.checksum,
                                             "checksum" => nil, "file_size" => nil, "download_url" => nil, "error" => nil)
        end
      end

      response "200", "an original readable as it is", document: false do
        schema "$ref" => "#/components/schemas/ReadableFile"
        let(:book) { add_book("comic.cbz") { build_cbz(_1) } }

        run_test! do |response|
          expect(response.parsed_body).to include("status" => "ready", "format" => "cbz", "checksum" => book.checksum, "file_size" => book.file_size,
                                                  "download_url" => download_api_v1_book_readable_file_url(book))
        end
      end

      response "200", "a converted file", document: false do
        schema "$ref" => "#/components/schemas/ReadableFile"
        before { convert }

        run_test! { |response| expect(response.parsed_body).to include("status" => "ready", "format" => "cbz", "checksum" => /\A\h{64}\z/, "error" => nil) }
      end

      response "200", "a failed conversion", document: false do
        schema "$ref" => "#/components/schemas/ReadableFile"
        let(:book) { add_book("locked.mobi") { sample_books.mobi(_1, encryption: 2) } }
        before { convert }

        run_test! do |response|
          expect(response.parsed_body).to include("status" => "failed", "download_url" => nil,
                                                  "error" => { "code" => "drm_protected", "message" => "The book is protected by DRM and cannot be read." })
          User.sole.update!(locale: "fr")
          get "/api/v1/books/#{book.id}/readable_file", headers: { "Authorization" => self.Authorization }
          expect(self.response.parsed_body.dig("error", "message")).to eq(I18n.t("extractors.errors.drm_protected", locale: :fr))
        end
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown or removed book, or file missing on disk" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { FileUtils.rm(book.absolute_path) }

        run_test!

        context "when the book is unknown" do # rubocop:disable RSpec/EmptyExampleGroup -- run_test! defines the example
          let(:book_id) { 0 }

          before { book }

          run_test!
        end
      end
    end

    post "Ask for the file to read" do
      operationId "requestReadableFile"
      tags "Books"
      description <<~TEXT
        Starts the conversion when one is needed. Repeat this request every few seconds until `status` is `ready` or `failed`: a running
        conversion is never started twice, and one that was lost is started again. After `failed`, it tries again: only repeat it when the
        user asks. Converted files are cleaned from a cache of limited size, least recently used first: download each one once ready, and
        ask for a few at a time. Rate limited to 120 per minute.
      TEXT
      produces "application/json"
      security [ { bearer: [] } ]

      response "202", "the conversion waits or runs" do
        schema "$ref" => "#/components/schemas/ReadableFile"

        run_test! do |response|
          expect(response.parsed_body).to include("status" => "pending", "format" => "cbz", "download_url" => nil)
          expect(ReadableFileJob).to have_been_enqueued.with(book)
        end
      end

      response "200", "the file is ready" do
        schema "$ref" => "#/components/schemas/ReadableFile"
        before { convert }

        run_test! { |response| expect(response.parsed_body).to include("status" => "ready", "download_url" => download_api_v1_book_readable_file_url(book)) }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test! { expect(ReadableFileJob).not_to have_been_enqueued }
      end

      response "404", "unknown or removed book, or file missing on disk" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { book.update_columns(removed_at: Time.current) }

        run_test! { expect(ReadableFileJob).not_to have_been_enqueued }
      end

      response "429", "rate limited (120 per minute)" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { allow(Api::V1::ReadableFilesController.cache_store).to receive(:increment).and_return(121) }

        run_test!
      end
    end
  end

  # Set as raw content: rswag validates a response `schema` by parsing the body as JSON.
  binary = { "*/*" => { schema: { type: :string, format: :binary } } }

  path "/api/v1/books/{book_id}/readable_file/download" do
    parameter name: :book_id, in: :path, schema: { type: :integer, format: :int64 }

    get "Download the file to read" do
      operationId "downloadReadableFile"
      tags "Books"
      description "Streams the file described by `getReadableFile`; supports `Range` requests, and the `ETag` changes with the file. Rate limited to 60 per minute."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :Range, in: :header, type: :string, required: false

      let(:Range) { nil }

      response "200", "the file" do
        metadata[:response][:content] = binary
        before { convert }

        run_test! do |response|
          expect(response.headers["Content-Type"]).to start_with("application/vnd.comicbook+zip")
          expect(response.headers["Content-Disposition"]).to include("Moonbase.cbz")
          expect(Digest::SHA256.hexdigest(response.body.b)).to eq(ReadableFile.for(book).checksum)
        end
      end

      response "206", "a byte range" do
        metadata[:response][:content] = binary
        let(:Range) { "bytes=0-9" }
        before { convert }

        run_test! { |response| expect(response.body.bytesize).to eq(10) }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "unknown or removed book, or file missing on disk" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { FileUtils.rm(book.absolute_path) }

        run_test!
      end

      response "409", "not converted yet, or the conversion failed" do
        schema "$ref" => "#/components/schemas/ApiError"

        run_test! { |response| expect(response.parsed_body.dig("error", "code")).to eq("not_ready") }
      end

      response "429", "rate limited (60 per minute)" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { allow(Api::V1::ReadableFilesController.cache_store).to receive(:increment).and_return(61) }

        run_test!
      end
    end
  end

  it "downloads an original that needs no conversion" do
    epub = add_book("plain.epub") { sample_books.epub(_1, title: "Plain", author: "Ada") }
    get "/api/v1/books/#{epub.id}/readable_file/download", headers: headers

    expect(response.body.b).to eq(File.binread(epub.absolute_path))
    expect(response.headers["Content-Type"]).to start_with("application/epub+zip")
  end
end
# rubocop:enable RSpec/ScatteredSetup, RSpec/MultipleMemoizedHelpers, RSpec/VariableName
