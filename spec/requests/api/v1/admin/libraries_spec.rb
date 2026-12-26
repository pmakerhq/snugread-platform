require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/VariableName, RSpec/MultipleMemoizedHelpers -- rswag response groups each need their own setup

RSpec.describe "API v1 admin libraries", :library_roots do
  include_context "with an API token"

  let!(:library) { create(:library, name: "Novels") }
  let(:folder) { external_root.join("comics").tap(&:mkpath) }

  path "/api/v1/admin/libraries" do
    get "List libraries with their administration details" do
      operationId "listAdminLibraries"
      tags "Administration: libraries"
      description "Ordered by name."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :cursor, in: :query, type: :string, required: false, description: "Opaque, from meta.next_cursor"
      parameter name: :per_page, in: :query, type: :integer, required: false, description: "Default 100, clamped to 1..500"
      let(:cursor) { nil }
      let(:per_page) { nil }

      response "200", "a page of libraries" do
        schema "$ref" => "#/components/schemas/AdminLibraryList"
        before do
          create(:library, name: "Comics", kind: :external, path: folder.to_s)
          create_list(:book, 2, library: library, status: "ready")
          create(:book, library: library, status: "failed")
        end

        run_test! do |response|
          comics, novels = response.parsed_body["data"]
          expect(comics).to include("name" => "Comics", "kind" => "external", "path" => folder.to_s, "writable" => false, "last_scanned_at" => nil)
          expect(novels).to include("writable" => true, "book_counts" => { "pending" => 0, "ready" => 2, "failed" => 1, "missing" => 0 })
        end
      end

      include_context "with refusals of non-admins"

      response "422", "invalid cursor" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:cursor) { "tampered" }

        run_test!
      end
    end

    post "Create a library" do
      operationId "createLibrary"
      tags "Administration: libraries"
      description "A managed library gets its own folder; an external one points at an existing folder. A scan starts at once."
      consumes "application/json"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/AdminLibraryCreate" }
      let(:payload) { { name: "Comics", kind: "external", path: folder.to_s } }

      response "201", "the library" do
        schema "$ref" => "#/components/schemas/AdminLibrary"

        run_test! do |response|
          created = Library.find_by!(name: "Comics")
          expect(response.parsed_body).to include("id" => created.id, "slug" => "comics", "writable" => false)
          expect(LibraryScanJob).to have_been_enqueued.with(created)
        end
      end

      response "201", "a managed library ignores the path", document: false do
        let(:payload) { { name: "Poems", kind: "managed", path: "/etc", writable: nil } }

        run_test! { |response| expect(response.parsed_body).to include("path" => library_root.join("poems").to_s, "writable" => true) }
      end

      include_context "with refusals of non-admins"

      response "422", "missing or taken name, unknown kind or refused path" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { name: "Novels", kind: "external", path: roots_dir.to_s } }

        run_test! do |response|
          expect(response.parsed_body.dig("error", "details").keys).to contain_exactly("name", "path")
          expect(Library.count).to eq(1)
        end
      end

      response "422", "the folder cannot be created", document: false do
        let(:payload) { { name: "Poems", kind: "managed" } }
        before { allow(FileUtils).to receive(:mkdir_p).and_raise(Errno::EACCES) }

        run_test! { |response| expect(response.parsed_body.dig("error", "details").keys).to eq([ "path" ]) }
      end
    end
  end

  path "/api/v1/admin/libraries/{id}" do
    parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }
    let(:id) { library.id }

    get "Read a library" do
      operationId "getAdminLibrary"
      tags "Administration: libraries"
      produces "application/json"
      security [ { bearer: [] } ]

      response "200", "the library" do
        schema "$ref" => "#/components/schemas/AdminLibrary"
        run_test! { |response| expect(response.parsed_body).to include("name" => "Novels", "path" => library.path) }
      end

      include_context "with refusals of non-admins"

      response "404", "unknown library" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test!
      end
    end

    patch "Update a library" do
      operationId "updateLibrary"
      tags "Administration: libraries"
      description "The kind of a library and the folder of an external one never change. A managed library renames its folder, `path` and `slug` after its new name, in the background."
      consumes "application/json"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/AdminLibraryUpdate" }
      let(:payload) { { name: "Fiction", writable: false } }

      response "200", "the updated library" do
        schema "$ref" => "#/components/schemas/AdminLibrary"

        run_test! { |response| expect(response.parsed_body).to include("name" => "Fiction", "slug" => "novels", "writable" => true) }
      end

      response "200", "an external library becomes writable, but keeps its folder and kind", document: false do
        let(:library) { create(:library, name: "Comics", kind: :external, path: folder.to_s) }
        let(:payload) { { name: nil, writable: true, path: "/tmp", kind: "managed" } }

        run_test! { expect(library.reload).to have_attributes(name: "Comics", writable: true, path: folder.to_s, kind: "external") }
      end

      include_context "with refusals of non-admins"

      response "404", "unknown library" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test!
      end

      response "422", "blank or taken name, or a folder the server cannot write to" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { name: "" } }

        run_test! { |response| expect(response.parsed_body.dig("error", "details").keys).to eq([ "name" ]) }
      end
    end

    delete "Delete a library" do
      operationId "deleteLibrary"
      tags "Administration: libraries"
      description <<~TEXT
        Removes the library, its books and their reading data from SnugRead. The files stay on disk. Runs in the background, which can take
        minutes for a large library: the library is listed until it is done, then answers 404. Its books become tombstones in `listBooks`.
      TEXT
      produces "application/json"
      security [ { bearer: [] } ]

      response "202", "the deletion is queued" do
        let(:file) { File.join(library.path, "book.epub") }
        let!(:book) { create(:book, library: library, relative_path: "book.epub", status: "ready") }
        before { FileUtils.touch(file) }

        run_test! do
          expect(LibraryDeletionJob).to have_been_enqueued.with(library)
          perform_enqueued_jobs(only: LibraryDeletionJob)
          expect(Library.exists?(library.id)).to be(false)
          expect(File.exist?(file)).to be(true)
          get "/api/v1/books", params: { updated_since: 1.minute.ago.iso8601 }, headers: { "Authorization" => self.Authorization }
          expect(response.parsed_body["data"]).to contain_exactly(include("id" => book.id, "deleted" => true))
        end
      end

      include_context "with refusals of non-admins"

      response "404", "unknown library" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test!
      end
    end
  end

  path "/api/v1/admin/libraries/{library_id}/rescan" do
    parameter name: :library_id, in: :path, schema: { type: :integer, format: :int64 }
    let(:library_id) { library.id }

    post "Scan a library again" do
      operationId "rescanLibrary"
      tags "Administration: libraries"
      description "Runs in the background. `last_scanned_at` changes when it is done."
      produces "application/json"
      security [ { bearer: [] } ]
      before { clear_enqueued_jobs }

      response "202", "the scan is queued" do
        run_test! { expect(LibraryScanJob).to have_been_enqueued.with(library) }
      end

      include_context "with refusals of non-admins"

      response "404", "unknown library" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:library_id) { 0 }

        run_test!
      end

      response "429", "more than 10 requests in a minute" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { 10.times { post "/api/v1/admin/libraries/0/rescan", headers: { "Authorization" => self.Authorization } } }

        run_test! { expect(LibraryScanJob).not_to have_been_enqueued }
      end
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/VariableName, RSpec/MultipleMemoizedHelpers
