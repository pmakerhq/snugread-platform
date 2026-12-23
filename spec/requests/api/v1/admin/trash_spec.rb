require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/VariableName, RSpec/MultipleMemoizedHelpers -- rswag response groups each need their own setup

RSpec.describe "API v1 admin trash", :backup_root, :library_roots do
  include_context "with an API token"

  let(:library) { create(:library) }
  let(:emma) { add_book("Emma") }
  let!(:entry) { Trash.move!(emma, by: user) }

  def add_book(title)
    File.write(File.join(library.path, "#{title}.epub"), "content of #{title}")
    create(:book, library: library, relative_path: "#{title}.epub", title: title, status: "ready")
  end

  path "/api/v1/admin/trash" do
    get "List removed books" do
      operationId "listTrash"
      tags "Administration: trash"
      description "Last removed first."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :cursor, in: :query, type: :string, required: false, description: "Opaque, from meta.next_cursor"
      parameter name: :per_page, in: :query, type: :integer, required: false, description: "Default 100, clamped to 1..500"
      let(:cursor) { nil }
      let(:per_page) { nil }

      response "200", "a page of entries" do
        schema "$ref" => "#/components/schemas/TrashList"

        run_test! do |response|
          expect(response.parsed_body["data"]).to contain_exactly(
            include("id" => entry.id, "title" => "Emma", "book_id" => emma.id, "library_id" => library.id, "path" => "Emma.epub",
                    "cover" => nil, "file_size" => 15, "removed_by" => user.email_address)
          )
          expect(response.parsed_body["meta"]).to eq("next_cursor" => nil, "per_page" => 100, "total_count" => 1, "total_size" => 15, "retention_days" => 30)
        end

        it "pages with the cursor, and lists a file whose book is gone" do
          headers = { "Authorization" => self.Authorization }
          Trash.move!(add_book("Persuasion"), by: user)
          emma.destroy!

          get "/api/v1/admin/trash", params: { per_page: 1 }, headers: headers
          expect(response.parsed_body["data"].pluck("title")).to eq([ "Persuasion" ])
          get "/api/v1/admin/trash", params: { per_page: 1, cursor: response.parsed_body.dig("meta", "next_cursor") }, headers: headers
          expect(response.parsed_body["data"]).to contain_exactly(include("title" => "Emma", "book_id" => nil, "library_id" => nil, "path" => entry.original_path))
        end
      end

      include_context "with refusals of non-admins"

      response "422", "invalid cursor" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:cursor) { "tampered" }

        run_test!
      end
    end
  end

  path "/api/v1/admin/trash/{id}" do
    parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }
    let(:id) { entry.id }

    delete "Delete a removed book for good" do
      operationId "deleteTrashEntry"
      tags "Administration: trash"
      description "Irreversible: deletes the file, the book and its reading data."
      produces "application/json"
      security [ { bearer: [] } ]

      response "204", "deleted" do
        run_test! do
          expect(Book.exists?(emma.id)).to be(false)
          expect(File.exist?(entry.backup_path)).to be(false)
          get "/api/v1/books", params: { updated_since: 1.minute.ago.iso8601 }, headers: { "Authorization" => self.Authorization }
          expect(response.parsed_body["data"]).to contain_exactly(include("id" => emma.id, "deleted" => true))
        end
      end

      include_context "with refusals of non-admins"

      response "404", "unknown entry, or already restored" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { Trash.restore!(entry) }

        run_test! { expect(Book.exists?(emma.id)).to be(true) }
      end
    end
  end

  path "/api/v1/admin/trash/{id}/restore" do
    parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }
    let(:id) { entry.id }

    post "Restore a removed book" do
      operationId "restoreTrashEntry"
      tags "Administration: trash"
      description "Puts the file back into its library, with the reading data of the book."
      produces "application/json"
      security [ { bearer: [] } ]

      response "200", "restored" do
        schema "$ref" => "#/components/schemas/TrashRestoration"

        run_test! do |response|
          expect(response.parsed_body).to eq("book_id" => emma.id, "path" => "Emma.epub")
          expect(emma.reload.removed_at).to be_nil
          expect(File.file?(emma.absolute_path)).to be(true)
        end
      end

      include_context "with refusals of non-admins"

      response "404", "unknown entry" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test!
      end

      response "422", "the book cannot be restored (`restore_refused`), the message says why" do
        schema "$ref" => "#/components/schemas/ApiError"
        before { File.delete(entry.backup_path) }

        run_test! do |response|
          expect(response.parsed_body["error"]).to eq("code" => "restore_refused", "message" => I18n.t("trash.errors.file_gone"))
          expect(emma.reload.removed_at).to be_present
        end
      end
    end
  end

  describe "what a syncing client sees" do
    let(:headers) { { "Authorization" => self.Authorization } }

    # The book in a sync since a moment ago: exactly one row, whatever happened to it.
    def synced(book)
      get "/api/v1/books", params: { updated_since: 1.minute.ago.iso8601(3) }, headers: headers
      response.parsed_body["data"].select { _1["id"] == book.id }.sole
    end

    it "a tombstone once removed, the book once restored, a tombstone again once purged", :aggregate_failures do
      expect(synced(emma)).to include("deleted" => true)
      post "/api/v1/admin/trash/#{entry.id}/restore", headers: headers
      expect(synced(emma)).to include("title" => "Emma", "status" => "pending")
      delete "/api/v1/books/#{emma.id}", headers: headers
      expect(synced(emma)).to include("deleted" => true)
      delete "/api/v1/admin/trash/#{Trash.entries.sole.id}", headers: headers
      expect(Book.exists?(emma.id)).to be(false)
      expect(synced(emma)).to include("deleted" => true)
    end

    it "a tombstone for a book whose file had vanished", :aggregate_failures do
      lost = add_book("Lost")
      File.delete(lost.absolute_path)
      delete "/api/v1/books/#{lost.id}", headers: headers
      expect(response).to have_http_status(:no_content)
      expect(synced(lost)).to include("deleted" => true)
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/VariableName, RSpec/MultipleMemoizedHelpers
