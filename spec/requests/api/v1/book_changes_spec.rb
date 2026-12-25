require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/MultipleMemoizedHelpers, RSpec/ScatteredSetup, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 history of a book", :backup_root, :library_roots do
  include_context "with an API token"

  let(:library) { create(:library) }
  let(:book) { create(:book, library:, title: "Emma", status: "ready") }
  let(:id) { book.id }

  def change(**attributes) = book.book_changes.create!(field: "title", old_value: "Ema", new_value: "Emma", source: "user", **attributes)

  def backup
    book.file_backups.create!(original_path: "/books/emma.epub", backup_path: FileBackups.root.join("emma.epub").to_s, reason: "write_back", file_size: 12, checksum: "a" * 64)
  end

  path "/api/v1/books/{id}/changes" do
    get "List the changes made to the details of a book" do
      operationId "listBookChanges"
      tags "Books"
      description "Admins only. Newest first: one entry for each field, covers excluded. A single change cannot be undone; `restoreFileBackup` with its `file_backup_id` puts the file back as it was before it, " \
                  "with every change written at the same time, and the details are read from the file again."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }
      parameter name: :cursor, in: :query, type: :string, required: false, description: "Opaque, from meta.next_cursor"
      parameter name: :per_page, in: :query, type: :integer, required: false, description: "Default 100, clamped to 1..500"
      let(:cursor) { nil }
      let(:per_page) { nil }

      response "200", "a page of changes" do
        schema "$ref" => "#/components/schemas/BookChangeList"
        let(:copy) { backup }
        before do
          change(created_at: 1.day.ago, file_backup: copy)
          change(field: "tags", old_value: "novel", new_value: nil, source: "google_books")
          create(:book, title: "Other").book_changes.create!(field: "title", new_value: "Other", source: "file")
        end

        run_test! do |response|
          expect(response.parsed_body["data"]).to match([
            a_hash_including("field" => "tags", "old_value" => "novel", "new_value" => nil, "source" => "google_books", "file_backup_id" => nil),
            a_hash_including("field" => "title", "old_value" => "Ema", "new_value" => "Emma", "source" => "user", "file_backup_id" => copy.id)
          ])
        end

        it "pages with the cursor" do
          headers = { "Authorization" => self.Authorization }
          get "/api/v1/books/#{id}/changes", params: { per_page: 1 }, headers: headers
          expect(response.parsed_body["data"].pluck("field")).to eq([ "tags" ])
          get "/api/v1/books/#{id}/changes", params: { per_page: 1, cursor: response.parsed_body.dig("meta", "next_cursor") }, headers: headers
          expect(response.parsed_body["data"].pluck("field")).to eq([ "title" ])
        end
      end

      response "200", "nothing to restore in a read-only library", document: false do
        schema "$ref" => "#/components/schemas/BookChangeList"
        before do
          change(file_backup: backup)
          Library.where(id: library.id).update_all(kind: "external", writable: false)
        end

        run_test! { |response| expect(response.parsed_body["data"].sole).to include("file_backup_id" => nil) }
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

        run_test!
      end
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/MultipleMemoizedHelpers, RSpec/ScatteredSetup, RSpec/VariableName
