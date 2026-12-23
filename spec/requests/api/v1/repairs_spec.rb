require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/MultipleMemoizedHelpers, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 repairs", :backup_root, :library_roots do
  let(:user) { create(:user, :admin) }
  let(:plaintext) { ApiToken.generate(user: user, name: "spec").last }
  let(:Authorization) { "Bearer #{plaintext}" }
  let(:library) { create(:library) }
  let(:external) { create(:library, kind: :external, path: external_root.join("ro").tap(&:mkpath).to_s) }
  let(:file) { Pathname(library.path).join("emma.epub") }
  let(:book) do
    sample_books.epub(file, title: "Emma", author: "Jane Austen")
    create(:book, library: library, relative_path: "emma.epub", title: "Emma", status: "ready", checksum: Digest::SHA256.file(file).hexdigest,
                  file_size: file.size, file_mtime: file.mtime)
  end
  let(:id) { book.id }

  # An edit written into the file, as MetadataWriteBackJob does it: the original waits in a backup.
  def write_back
    book.assign_metadata(Books::MetadataForm.new(book).tap { _1.title = "Emma, Revised" }, source: "user")
    MetadataWriteBackJob.perform_now(book.reload)
    book.file_backups.sole
  end

  path "/api/v1/books/{id}/epub_diagnosis" do
    get "Check an EPUB" do
      operationId "getEpubDiagnosis"
      tags "Repairs"
      description "Admins only. Reads the file and changes nothing."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }

      response "200", "what is wrong with the file, if anything" do
        schema "$ref" => "#/components/schemas/EpubDiagnosis"
        before { break_toc(book.absolute_path) }

        run_test! { |response| expect(response.parsed_body["issues"].pluck("code")).to include("broken_toc_link") }
      end

      it_behaves_like "an admin operation"

      response "404", "unknown or removed book, or not an EPUB" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test!
      end

      response "422", "the file cannot be read" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { File.write(book.absolute_path, "nope") }

        run_test!
      end
    end
  end

  path "/api/v1/books/{id}/epub_repairs" do
    post "Repair an EPUB" do
      operationId "startEpubRepair"
      tags "Repairs"
      description <<~TEXT
        Admins only. The original is backed up first and replaced only once the new file can be read. Read the repair again until its `status` is no longer `pending`.
        A read-only library is a 403 `read_only_library`. Rate limited to 10 per minute.
      TEXT
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }

      response "202", "the pending repair" do
        schema "$ref" => "#/components/schemas/EpubRepair"

        run_test! do |response|
          expect(response.parsed_body).to include("book_id" => id, "status" => "pending", "error" => nil)
          expect(EpubRepairJob).to have_been_enqueued.with(book, user)

          break_toc(book.absolute_path)
          book.update!(checksum: Digest::SHA256.file(file).hexdigest)
          EpubRepairJob.perform_now(book, user)
          expect(book.epub_repairs.sole).to have_attributes(id: response.parsed_body["id"], status: "repaired", user: user)
        end
      end

      it_behaves_like "an admin operation"

      response "403", "the library is read-only", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        before { Library.where(id: library.id).update_all(kind: "external", writable: false) }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "code")).to eq("read_only_library")
          expect(EpubRepairJob).not_to have_been_enqueued
        end
      end

      response "404", "unknown or removed book, or not an EPUB" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test!
      end

      response "429", "rate limited (10 per minute)" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { allow(Api::V1::EpubRepairsController.cache_store).to receive(:increment).and_return(11) }

        run_test!
      end
    end
  end

  path "/api/v1/libraries/{id}/epub_repairs" do
    post "Repair every EPUB of a library" do
      operationId "startLibraryEpubRepairs"
      tags "Repairs"
      description "Admins only. Books already repaired and unchanged since are skipped. Each book gets its own repair, listed once it starts. Rate limited to 10 per minute."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }
      let(:id) { library.id }

      before { book }

      response "202", "queued" do
        schema "$ref" => "#/components/schemas/QueuedCount"

        run_test! do |response|
          expect(response.parsed_body).to eq("queued_count" => 1)
          expect(EpubRepairJob).to have_been_enqueued.with(book, user)
        end
      end

      it_behaves_like "an admin operation"

      response "403", "the library is read-only", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        before { Library.where(id: library.id).update_all(kind: "external", writable: false) }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "code")).to eq("read_only_library")
          expect(EpubRepairJob).not_to have_been_enqueued
        end
      end

      response "404", "unknown library" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test!
      end

      response "429", "rate limited (10 per minute)" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { allow(Api::V1::LibraryEpubRepairsController.cache_store).to receive(:increment).and_return(11) }

        run_test!
      end
    end
  end

  path "/api/v1/epub_repairs" do
    get "List EPUB repairs" do
      operationId "listEpubRepairs"
      tags "Repairs"
      description "Admins only. Newest first."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :status, in: :query, schema: { type: :string, enum: EpubRepair::STATUSES }, required: false
      parameter name: :library_id, in: :query, schema: { type: :integer, format: :int64 }, required: false
      parameter name: :cursor, in: :query, type: :string, required: false, description: "Opaque, from meta.next_cursor"
      parameter name: :per_page, in: :query, type: :integer, required: false, description: "Default 100, clamped to 1..500"
      let!(:repair) { create(:epub_repair, book: book, status: "repaired", fixes: [ { code: "missing_language", entry: "content.opf", detail: "added dc:language en" } ]) }

      response "200", "a page of repairs" do
        schema "$ref" => "#/components/schemas/EpubRepairList"

        run_test! do |response|
          expect(response.parsed_body["data"].sole).to include("id" => repair.id, "book_title" => "Emma", "status" => "repaired",
                                                                "fixes" => [ { "code" => "missing_language", "entry" => "content.opf", "detail" => "added dc:language en" } ])
        end
      end

      response "200", "by status and library", document: false do
        schema "$ref" => "#/components/schemas/EpubRepairList"
        let(:status) { "repaired" }
        let(:library_id) { external.id }

        run_test! { |response| expect(response.parsed_body["data"]).to be_empty }
      end

      response "422", "unknown status", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:status) { "broken" }

        run_test! { |response| expect(response.parsed_body.dig("error", "details").keys).to eq([ "status" ]) }
      end

      it_behaves_like "an admin operation"

      response "422", "invalid cursor" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:cursor) { "tampered" }

        run_test! { |response| expect(response.parsed_body.dig("error", "code")).to eq("invalid_cursor") }
      end
    end
  end

  path "/api/v1/epub_repairs/{id}" do
    get "Read an EPUB repair" do
      operationId "getEpubRepair"
      tags "Repairs"
      description "Admins only."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }
      let(:id) { create(:epub_repair, book: book, status: "failed", error_message: "epub_repairs.errors.busy").id }

      response "200", "the repair" do
        schema "$ref" => "#/components/schemas/EpubRepair"

        run_test! { |response| expect(response.parsed_body).to include("status" => "failed", "error" => I18n.t("epub_repairs.errors.busy")) }
      end

      it_behaves_like "an admin operation"

      response "404", "unknown id" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test!
      end
    end
  end

  path "/api/v1/books/{id}/pdf_repair" do
    get "Read the state of a PDF repair" do
      operationId "getPdfRepair"
      tags "Repairs"
      description "Admins only."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }
      let(:book) { create(:book, library: library, relative_path: "papyrus.pdf", format: "pdf", status: "failed", error_message: Book::PDF_MALFORMED) }

      response "200", "the state" do
        schema "$ref" => "#/components/schemas/PdfRepair"

        run_test! { |response| expect(response.parsed_body).to eq("book_id" => id, "running" => false, "repairable" => true) }
      end

      it_behaves_like "an admin operation"

      response "404", "unknown or removed book" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test!
      end
    end

    post "Repair a damaged PDF" do
      operationId "startPdfRepair"
      tags "Repairs"
      description <<~TEXT
        Admins only, for a book whose file is damaged. The original is backed up first and replaced only once the new file can be read.
        Read the state until `running` is false: `repairable` is then false after a success, whose file is read again, and still true after a failure.
        A read-only library is a 403 `read_only_library`. Rate limited to 10 per minute.
      TEXT
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }
      let(:book) { create(:book, library: library, relative_path: "papyrus.pdf", format: "pdf", status: "failed", error_message: Book::PDF_MALFORMED) }

      response "202", "queued" do
        schema "$ref" => "#/components/schemas/PdfRepair"

        run_test! do |response|
          expect(response.parsed_body).to eq("book_id" => id, "running" => true, "repairable" => true)
          expect(PdfRepairJob).to have_been_enqueued.with(book, "en")
        end
      end

      response "202", "already running: not queued twice", document: false do
        schema "$ref" => "#/components/schemas/PdfRepair"
        before { book.track(:repairing) }

        run_test! do |response|
          expect(response.parsed_body["running"]).to be true
          expect(PdfRepairJob).not_to have_been_enqueued
        end
      end

      it_behaves_like "an admin operation"

      response "403", "the library is read-only", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:library) { external }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "code")).to eq("read_only_library")
          expect(PdfRepairJob).not_to have_been_enqueued
        end
      end

      response "404", "unknown or removed book" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test!
      end

      response "422", "not a damaged PDF" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { book.update!(error_message: "extractors.errors.pdf_encrypted") }

        run_test! { expect(PdfRepairJob).not_to have_been_enqueued }
      end

      response "429", "rate limited (10 per minute)" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { allow(Api::V1::PdfRepairsController.cache_store).to receive(:increment).and_return(11) }

        run_test!
      end
    end
  end

  path "/api/v1/books/{id}/file_backups" do
    get "List the earlier versions of a book file" do
      operationId "listFileBackups"
      tags "Repairs"
      description "Admins only. Copies made before SnugRead wrote metadata into the file, newest first."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }
      parameter name: :cursor, in: :query, type: :string, required: false, description: "Opaque, from meta.next_cursor"
      parameter name: :per_page, in: :query, type: :integer, required: false, description: "Default 100, clamped to 1..500"

      response "200", "a page of backups" do
        schema "$ref" => "#/components/schemas/FileBackupList"
        let!(:backup) { write_back }

        run_test! do |response|
          expect(response.parsed_body["data"].sole).to include("id" => backup.id, "restored_at" => nil)
          expect(response.parsed_body["data"].sole["changes"]).to include("field" => "title", "old_value" => "Emma", "new_value" => "Emma, Revised")
          expect(response.body).not_to include(backup.backup_path)
        end
      end

      it_behaves_like "an admin operation"

      response "404", "unknown or removed book" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test!
      end

      response "422", "invalid cursor" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:cursor) { "tampered" }

        run_test! { |response| expect(response.parsed_body.dig("error", "code")).to eq("invalid_cursor") }
      end
    end
  end

  path "/api/v1/books/{id}/file_restores" do
    post "Restore an earlier version of a book file" do
      operationId "restoreFileBackup"
      tags "Repairs"
      description <<~TEXT
        Admins only. The current file is backed up first. The restored file's own metadata is then read again in the background and reaches clients on their next sync.
        A read-only library is a 403 `read_only_library`. Rate limited to 10 per minute.
      TEXT
      consumes "application/json"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/FileRestoreCreate" }
      let(:original) { book && file.binread }
      let!(:backup) { original && write_back }
      let(:payload) { { file_backup_id: backup.id } }

      response "200", "the book, its file restored" do
        schema "$ref" => "#/components/schemas/Book"

        run_test! do |response|
          expect(response.parsed_body).to include("id" => id, "checksum" => Digest::SHA256.hexdigest(original))
          expect(file.binread).to eq(original)
          expect(book.file_backups.where(reason: "restore").count).to eq(1)
          expect(BookAnalysisJob).to have_been_enqueued.with(book)
        end
      end

      response "400", "no file_backup_id" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { {} }

        run_test!
      end

      it_behaves_like "an admin operation"

      response "403", "the library is read-only", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        before { Library.where(id: library.id).update_all(kind: "external", writable: false) }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "code")).to eq("read_only_library")
          expect(BookAnalysisJob).not_to have_been_enqueued
        end
      end

      response "404", "unknown book, or a backup of another book" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { file_backup_id: FileBackup.create!(backup.attributes.except("id").merge("book_id" => create(:book).id)).id } }

        run_test! { expect(backup.reload.restored_at).to be_nil }
      end

      response "422", "the backup or the book file is missing" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { File.delete(backup.backup_path) }

        run_test! { expect(file).to exist }
      end

      response "429", "rate limited (10 per minute)" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { allow(Api::V1::FileRestoresController.cache_store).to receive(:increment).and_return(11) }

        run_test!
      end
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/MultipleMemoizedHelpers, RSpec/VariableName
