require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/MultipleMemoizedHelpers, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 duplicates", :backup_root, :library_roots do
  let(:user) { create(:user, :admin) }
  let(:plaintext) { ApiToken.generate(user: user, name: "spec").last }
  let(:Authorization) { "Bearer #{plaintext}" }
  let(:library) { create(:library) }
  let(:external) { create(:library, kind: :external, path: external_root.join("ro").tap(&:mkpath).to_s) }
  let!(:emma) { add_book(library, "emma.epub") }
  let!(:copy) { add_book(library, "copy/emma.epub") }
  let!(:group) { DuplicateGroup.create!(kind: :same_file, match_key: "a" * 64) }
  let(:id) { group.id }

  def add_book(library, path, checksum: "a" * 64)
    Pathname(library.path).join(path).tap { _1.dirname.mkpath }.write("Emma")
    create(:book, library: library, relative_path: path, title: "Emma", status: "ready", checksum: checksum)
  end


  path "/api/v1/duplicate_groups" do
    get "List duplicates" do
      operationId "listDuplicateGroups"
      tags "Duplicates"
      description "Admins only. Last changed first."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :resolution, in: :query, schema: { type: :string, enum: %w[ open resolved ] }, required: false, description: "Default open; resolved means kept or ignored"
      parameter name: :cursor, in: :query, type: :string, required: false, description: "Opaque, from meta.next_cursor"
      parameter name: :per_page, in: :query, type: :integer, required: false, description: "Default and maximum 50"

      response "200", "a page of groups with their books" do
        schema "$ref" => "#/components/schemas/DuplicateGroupList"

        run_test! do |response|
          group_json = response.parsed_body["data"].sole
          expect(group_json).to include("id" => id, "kind" => "same_file", "resolution" => "open", "kept_book_id" => nil)
          expect(group_json["books"].map { [ _1.dig("book", "id"), _1["relative_path"], _1["writable"] ] }).to eq([ [ emma.id, "emma.epub", true ], [ copy.id, "copy/emma.epub", true ] ])
          expect(response.parsed_body["meta"]).to eq("next_cursor" => nil, "per_page" => 50)
        end
      end

      response "200", "resolved groups only", document: false do
        schema "$ref" => "#/components/schemas/DuplicateGroupList"
        let(:resolution) { "resolved" }
        let!(:ignored) { DuplicateGroup.create!(kind: :same_file, match_key: "b" * 64, resolution: :ignored) }

        run_test! { |response| expect(response.parsed_body["data"].pluck("id")).to eq([ ignored.id ]) }
      end

      response "422", "unknown resolution", document: false do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:resolution) { "kept" }

        run_test! { |response| expect(response.parsed_body.dig("error", "details").keys).to eq([ "resolution" ]) }
      end

      response "200", "pages with the cursor", document: false do
        schema "$ref" => "#/components/schemas/DuplicateGroupList"
        let(:per_page) { 1 }
        let!(:older) { DuplicateGroup.create!(kind: :same_file, match_key: "b" * 64, updated_at: 1.day.ago) }

        run_test! do |response|
          expect(response.parsed_body["data"].pluck("id")).to eq([ id ])
          get "/api/v1/duplicate_groups", params: { per_page: 1, cursor: response.parsed_body.dig("meta", "next_cursor") }, headers: { "Authorization" => self.Authorization }
          expect(self.response.parsed_body["data"].pluck("id")).to eq([ older.id ])
        end
      end

      it_behaves_like "an admin operation"

      response "422", "invalid cursor" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:cursor) { "tampered" }

        run_test! { |response| expect(response.parsed_body.dig("error", "code")).to eq("invalid_cursor") }
      end
    end
  end

  path "/api/v1/duplicate_groups/{id}" do
    get "Read a duplicate group" do
      operationId "getDuplicateGroup"
      tags "Duplicates"
      description "Admins only."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }

      response "200", "the group" do
        schema "$ref" => "#/components/schemas/DuplicateGroup"

        run_test! { |response| expect(response.parsed_body["id"]).to eq(id) }
      end

      it_behaves_like "an admin operation"

      response "404", "unknown id" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test!
      end
    end
  end

  path "/api/v1/duplicate_groups/{id}/keep" do
    patch "Mark one book as the one to keep" do
      operationId "keepDuplicateGroupBook"
      tags "Duplicates"
      description "Admins only. Records the decision; no book or file is touched."
      consumes "application/json"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/DuplicateGroupKeep" }
      let(:payload) { { book_id: emma.id } }

      response "200", "the resolved group" do
        schema "$ref" => "#/components/schemas/DuplicateGroup"

        run_test! do |response|
          expect(response.parsed_body).to include("resolution" => "kept", "kept_book_id" => emma.id)
          expect(group.reload.resolved_by).to eq(user)
          expect(copy.reload.removed_at).to be_nil
        end
      end

      it_behaves_like "an admin operation"

      response "404", "unknown id" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test!
      end

      response "422", "the book is not in the group" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { book_id: create(:book).id } }

        run_test! { expect(group.reload).to be_resolution_open }
      end
    end
  end

  path "/api/v1/duplicate_groups/{id}/keep_only" do
    patch "Keep one book and move the others to the trash" do
      operationId "keepOnlyDuplicateGroupBook"
      tags "Duplicates"
      description <<~TEXT
        Admins only. Every other book of the group goes to the trash, except in a read-only library, where it stays in place. Ask for a confirmation first.
        The group may no longer exist afterwards.
      TEXT
      consumes "application/json"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }
      parameter name: :payload, in: :body, required: true, schema: { "$ref" => "#/components/schemas/DuplicateGroupKeep" }
      let(:payload) { { book_id: emma.id } }

      response "200", "what was moved and what stayed" do
        schema "$ref" => "#/components/schemas/DuplicateGroupKeepOnlyResult"
        let!(:outside) { add_book(external, "emma.epub") }

        run_test! do |response|
          expect(response.parsed_body).to eq("kept_book_id" => emma.id, "trashed_book_ids" => [ copy.id ], "skipped_book_ids" => [ outside.id ])
          expect(copy.reload.removed_at).to be_present
          expect(File.read(Trash.entries.sole.backup_path)).to eq("Emma")
          expect([ emma, outside ].map { File.file?(_1.absolute_path) }).to eq([ true, true ])
          expect(outside.reload.removed_at).to be_nil
        end
      end

      it_behaves_like "an admin operation"

      response "404", "unknown id" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test!
      end

      response "422", "the book is not in the group; nothing is moved" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:payload) { { book_id: create(:book).id } }

        run_test! { expect(copy.reload.removed_at).to be_nil }
      end
    end
  end

  path "/api/v1/duplicate_groups/{id}/ignore" do
    patch "Mark a group as not duplicates" do
      operationId "ignoreDuplicateGroup"
      tags "Duplicates"
      description "Admins only."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }

      response "200", "the resolved group" do
        schema "$ref" => "#/components/schemas/DuplicateGroup"

        run_test! { |response| expect(response.parsed_body["resolution"]).to eq("ignored") }
      end

      it_behaves_like "an admin operation"

      response "404", "unknown id" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test!
      end
    end
  end

  path "/api/v1/duplicate_groups/{id}/reopen" do
    patch "Reopen a resolved group" do
      operationId "reopenDuplicateGroup"
      tags "Duplicates"
      description "Admins only. Books already in the trash stay there."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }

      response "200", "the open group" do
        schema "$ref" => "#/components/schemas/DuplicateGroup"
        before { group.keep!(emma, user) }

        run_test! { |response| expect(response.parsed_body).to include("resolution" => "open", "kept_book_id" => nil, "resolved_at" => nil) }
      end

      it_behaves_like "an admin operation"

      response "404", "unknown id" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test!
      end
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/ScatteredSetup, RSpec/MultipleMemoizedHelpers, RSpec/VariableName
