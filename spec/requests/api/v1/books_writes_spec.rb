require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/MultipleMemoizedHelpers, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 book management", :backup_root, :library_roots do
  let(:user) { create(:user, :admin) }
  let(:plaintext) { ApiToken.generate(user: user, name: "spec").last }
  let(:Authorization) { "Bearer #{plaintext}" }
  let(:library) { create(:library) }
  let(:book) do
    Pathname(library.path).join("Emma.epub").write("the only copy")
    create(:book, library: library, relative_path: "Emma.epub", title: "Emma", status: "ready").tap do |record|
      record.book_authors.create!(author: Author.create!(name: "Jane Austen"), role: "author")
      record.tags << Tag.for_name("Classics")
    end
  end
  let(:id) { book.id }

  path "/api/v1/books/{id}" do
    patch "Edit a book's metadata" do
      operationId "updateBook"
      tags "Books"
      description "Admins only. Edited fields are locked, then saved into the file and its place in the library as an edit on the web is."
      consumes "application/json"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/BookUpdate" }
      let(:payload) do
        { title: "Emma, volume 2", authors: [ { name: "Jane Austen" }, { name: "Ada Lovelace", role: "trl" } ], series_name: "Emma", series_position: "2.5",
          language: "en", publisher: "John Murray", published_on: "1815-12-23", isbn: "978-0-14-143951-8", description: "A match-maker.",
          subjects: [ "Classics", "Romance" ] }
      end

      response "200", "the updated book" do
        schema "$ref" => "#/components/schemas/Book"

        run_test! do |response|
          body = response.parsed_body
          expect(body).to include("title" => "Emma, volume 2", "language" => "en", "publisher" => "John Murray", "published_on" => "1815-12-23",
                                  "isbn" => "9780141439518", "description" => "A match-maker.", "subjects" => [ "Classics", "Romance" ])
          expect(body["authors"].map { _1.values_at("name", "role") }).to eq([ [ "Jane Austen", "author" ], [ "Ada Lovelace", "trl" ] ])
          expect(body["series"]).to include("name" => "Emma", "position" => 2.5)
          expect(body["locked_fields"]).to include("title", "authors", "series", "tags")
          expect(MetadataWriteBackJob).to have_been_enqueued.with(book)
        end
      end

      response "200", "omitted and null fields change nothing", document: false do
        schema "$ref" => "#/components/schemas/Book"
        let(:payload) { { publisher: "John Murray", title: nil, authors: nil, subjects: nil, status: "failed" } }

        run_test! do |response|
          expect(response.parsed_body).to include("title" => "Emma", "publisher" => "John Murray", "subjects" => [ "Classics" ], "status" => "ready",
                                                  "locked_fields" => [ "publisher" ])
          expect(response.parsed_body["authors"].pluck("name")).to eq([ "Jane Austen" ])
        end
      end

      response "200", "a subject with a comma stays whole", document: false do
        schema "$ref" => "#/components/schemas/Book"
        let(:payload) { { publisher: "John Murray" } }
        before { book.tags = [ Tag.for_name("Fiction, historical") ] }

        run_test! do |response|
          expect(response.parsed_body).to include("subjects" => [ "Fiction, historical" ], "locked_fields" => [ "publisher" ])
          patch "/api/v1/books/#{id}", params: { subjects: [ "Fiction, historical", " Romance ", "romance", "" ] }, headers: { "Authorization" => self.Authorization }, as: :json
          expect(self.response.parsed_body["subjects"]).to contain_exactly("Fiction, historical", "Romance")
        end
      end

      response "200", "empty values clear, unlock keeps the value", document: false do
        schema "$ref" => "#/components/schemas/Book"
        let(:payload) { { authors: [], subjects: [], publisher: "", series_position: "", unlock: [ "language" ] } }
        before do
          book.update!(series: Series.for_name("Emma"), series_position: 1, publisher: "Penguin", language: "en", locked_fields: [ "language" ],
                       metadata_sources: { "language" => "user" })
        end

        run_test! do |response|
          expect(response.parsed_body).to include("authors" => [], "subjects" => [], "publisher" => nil, "language" => "en")
          expect(response.parsed_body["series"]).to include("name" => "Emma", "position" => nil)
          expect(response.parsed_body["locked_fields"]).to contain_exactly("authors", "tags", "publisher", "series_position")
        end
      end

      describe "a suggestion of the review queue, edited first" do
        let(:headers) { { "Authorization" => self.Authorization } }

        before { book.update!(language: "en", metadata_sources: { "language" => "ai" }, ai_suggestion: { "title" => "Ema", "authors" => [], "confidence" => "medium" }) }

        it "leaves the queue with from_review, and keeps the values the AI had set", :aggregate_failures do
          patch "/api/v1/books/#{id}", params: { title: "Emma, volume 1", from_review: true }, headers: headers, as: :json
          expect(response.parsed_body).to include("title" => "Emma, volume 1", "language" => "en")
          expect(Book.awaiting_review).to be_empty
        end

        it "reads from_review like the other booleans", :aggregate_failures do
          patch "/api/v1/books/#{id}", params: { title: "Emma", from_review: "false" }, headers: headers, as: :json
          expect(Book.awaiting_review).to eq([ book ])
          patch "/api/v1/books/#{id}", params: { title: "Emma", from_review: "true" }, headers: headers, as: :json
          expect(Book.awaiting_review).to be_empty
        end

        it "stays in the queue without it, or when the values are refused", :aggregate_failures do
          patch "/api/v1/books/#{id}", params: { title: "Emma, volume 1" }, headers: headers, as: :json
          expect(Book.awaiting_review).to eq([ book ])
          patch "/api/v1/books/#{id}", params: { language: "klingon", from_review: true }, headers: headers, as: :json
          expect(response).to have_http_status(:unprocessable_content)
          expect(Book.awaiting_review).to eq([ book ])
        end
      end

      it_behaves_like "an admin operation"

      response "404", "unknown id" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test!
      end

      response "422", "invalid values; nothing is saved" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { title: "", published_on: "someday", publisher: "John Murray" } }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "details").keys).to eq([ "published_on" ])
          expect(book.reload).to have_attributes(title: "Emma", publisher: nil)
        end
      end

      response "422", "refused by the book itself", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { title: "", language: "klingon" } }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "details").keys).to contain_exactly("title", "language")
          expect(book.reload.title).to eq("Emma")
        end
      end
    end

    delete "Move a book to the trash" do
      operationId "deleteBook"
      tags "Books"
      description "Admins only. The file waits in the trash, from where it can be restored with its reading data; clients see a tombstone on their next sync."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }

      response "204", "moved to the trash" do
        run_test! do
          expect(book.reload.removed_at).to be_present
          expect(Trash.entries.sole).to have_attributes(book: book, details: include("removed_by_id" => user.id))
          expect(File.read(Trash.entries.sole.backup_path)).to eq("the only copy")
        end
      end

      response "204", "the file is already gone from the folder; synced clients still learn about it", document: false do
        before { File.delete(book.absolute_path) }

        run_test! do
          get "/api/v1/books", params: { updated_since: 1.minute.ago.iso8601 }, headers: { "Authorization" => self.Authorization }
          expect(response.parsed_body["data"]).to contain_exactly(include("id" => id, "deleted" => true))
          expect(Trash.entries).to be_empty
        end
      end

      it_behaves_like "an admin operation"

      response "403", "the library is read-only: its files are never removed", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:library) { create(:library, kind: :external, path: external_root.join("ro").tap(&:mkpath).to_s) }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "code")).to eq("read_only_library")
          expect(book.reload.removed_at).to be_nil
          expect(File.read(book.absolute_path)).to eq("the only copy")
        end
      end

      response "404", "unknown id, or already removed" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { Trash.move!(book) }

        run_test! { expect(Trash.entries.count).to eq(1) }
      end

      response "422", "the file could not be moved; it stays in place" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { allow(FileBackups).to receive(:stash!).and_raise(FileBackups::Error, "backup root is not writable") }

        run_test! do
          expect(book.reload.removed_at).to be_nil
          expect(File.file?(book.absolute_path)).to be true
        end
      end
    end
  end

  path "/api/v1/books/{id}/cover" do
    put "Replace the cover" do
      operationId "replaceBookCover"
      tags "Books"
      description "Admins only. JPEG, PNG or WebP, under 10 MB and at least 100 x 100 pixels. The cover is locked: scans and lookups no longer change it."
      consumes "multipart/form-data"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }
      parameter name: :cover, in: :formData, required: true,
                schema: { type: :object, required: [ "cover" ], properties: { cover: { type: :string, format: :binary } } }
      let(:bytes) { Snugread::SampleBooks.cover_image("Emma", "Jane Austen", format: ".png", width: 200, height: 300) }
      let(:cover) do
        file = Tempfile.new([ "cover", ".png" ], binmode: true).tap { _1.write(bytes) && _1.flush }
        Rack::Test::UploadedFile.new(file.path, "image/png")
      end

      response "200", "the book with its new cover, at a new URL" do
        schema "$ref" => "#/components/schemas/Book"
        let!(:old_blob_id) { attach_cover(book).then { book.cover.blob_id } }

        run_test! do |response|
          expect(book.reload.cover.blob_id).not_to eq(old_blob_id)
          expect(response.parsed_body["cover"]).to include("full_url" => cover_api_v1_book_url(book, v: book.cover.blob_id))
          expect(response.parsed_body["locked_fields"]).to eq([ "cover" ])
          expect(book.reload.cover.download).to eq(bytes)
        end
      end

      it_behaves_like "an admin operation"

      response "404", "unknown id" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test!
      end

      response "422", "not an accepted image; the current cover stays" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:bytes) { "%PDF-1.4\n%fake\n" }
        before { attach_cover(book) }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "details").keys).to eq([ "cover" ])
          expect(book.reload.cover.content_type).to eq("image/png")
          expect(book.locked_fields).to be_empty
        end
      end

      response "422", "no file", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:cover) { "a string" }

        run_test!
      end
    end

    post "Take the cover from the book file again" do
      operationId "resetBookCover"
      tags "Books"
      description "Admins only. The cover is unlocked and the file is read in the background: the cover of the book changes once `updated_at` does. " \
                  "A file without a cover leaves the current one."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }

      response "202", "queued; the book still has its current cover" do
        schema "$ref" => "#/components/schemas/Book"
        before { book.update!(locked_fields: %w[ title cover ], metadata_sources: { "title" => "user", "cover" => "user" }) }

        run_test! do |response|
          expect(response.parsed_body["locked_fields"]).to eq([ "title" ])
          expect(book.reload.metadata_sources).to eq("title" => "user")
          expect(BookAnalysisJob).to have_been_enqueued.with(book)
        end
      end

      it_behaves_like "an admin operation"

      response "404", "unknown id" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test! { expect(BookAnalysisJob).not_to have_been_enqueued }
      end
    end

    delete "Remove the cover" do
      operationId "deleteBookCover"
      tags "Books"
      description "Admins only. The cover is locked, so scans and lookups do not bring one back until `cover` is unlocked."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }

      response "204", "removed" do
        before { attach_cover(book) }

        run_test! do
          expect(book.reload.cover).not_to be_attached
          expect(book.locked_fields).to eq([ "cover" ])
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

  path "/api/v1/books/{id}/enrichment" do
    get "Read the state of a book's metadata lookup" do
      operationId "getBookEnrichment"
      tags "Books"
      description "Admins only."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }

      response "200", "the state" do
        schema "$ref" => "#/components/schemas/BookEnrichment"
        before { book.update_columns(activity: "enriching", enriched_at: Time.utc(2026, 1, 1)) }

        run_test! { |response| expect(response.parsed_body).to eq("book_id" => id, "running" => true, "enriched_at" => "2026-01-01T00:00:00.000Z") }
      end

      it_behaves_like "an admin operation"

      response "404", "unknown, removed or failed book" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { book.update!(status: "failed") }

        run_test!
      end
    end

    post "Look up a book's missing metadata" do
      operationId "startBookEnrichment"
      tags "Books"
      description <<~TEXT
        Admins only. Runs in the background and never replaces an edited value or one read from the file. Read the state until `enriched_at` differs from the value
        returned here, then read the book again. Rate limited to 10 per minute.
      TEXT
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }

      response "202", "queued" do
        schema "$ref" => "#/components/schemas/BookEnrichment"

        run_test! do |response|
          expect(response.parsed_body).to eq("book_id" => id, "running" => false, "enriched_at" => nil)
          expect(MetadataEnrichmentJob).to have_been_enqueued.with(id)
        end
      end

      it_behaves_like "an admin operation"

      response "404", "unknown, removed or failed book" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test! { expect(MetadataEnrichmentJob).not_to have_been_enqueued }
      end

      response "429", "rate limited (10 per minute)" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { allow(Api::V1::BookEnrichmentsController.cache_store).to receive(:increment).and_return(11) }

        run_test!
      end
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/MultipleMemoizedHelpers, RSpec/VariableName
