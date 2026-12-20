require "swagger_helper"
# rubocop:disable RSpec/ScatteredSetup, RSpec/MultipleMemoizedHelpers, RSpec/VariableName -- rswag response groups each need their own setup


RSpec.describe "API v1 books", :library_roots do
  let(:user) { create(:user) }
  let(:plaintext) { ApiToken.generate(user: user, name: "spec").last }
  let(:Authorization) { "Bearer #{plaintext}" } # rubocop:disable RSpec/VariableName
  let(:headers) { { "Authorization" => "Bearer #{plaintext}" } }
  let(:library) { create(:library) }
  let!(:book) do
    path = sample_books.epub(Pathname(library.path).join("Café.epub"), title: "Café Society", author: "Ada Lovelace")
    create(:book, library: library, relative_path: "Café.epub", file_size: path.size, title: "Café Society", status: "ready", checksum: "a" * 64).tap do |record|
      record.book_authors.create!(author: Author.create!(name: "Ada Lovelace"), role: "author")
    end
  end

  def create_cover(record)
    record.cover.attach(io: StringIO.new(EpubBuilder::PNG), filename: "cover.png", content_type: "image/png")
  end

  book_schema = {
    type: :object, required: %w[ id library_id title authors format download_url updated_at ],
    properties: {
      id: { type: :integer }, library_id: { type: :integer }, status: { type: :string, enum: %w[ pending ready failed missing ] },
      title: { type: :string, nullable: true }, sort_title: { type: :string, nullable: true },
      authors: { type: :array, items: { type: :object, properties: { id: { type: :integer }, name: { type: :string }, role: { type: :string } } } },
      series: { type: :object, nullable: true, properties: { id: { type: :integer }, name: { type: :string }, position: { type: :number, nullable: true } } },
      language: { type: :string, nullable: true }, publisher: { type: :string, nullable: true }, published_on: { type: :string, nullable: true },
      isbn: { type: :string, nullable: true }, description: { type: :string, nullable: true }, subjects: { type: :array, items: { type: :string } },
      format: { type: :string }, file_size: { type: :integer }, checksum: { type: :string },
      page_count: { type: :integer, nullable: true }, word_count: { type: :integer, nullable: true },
      cover: { type: :object, nullable: true, properties: { full_url: { type: :string }, thumb_url: { type: :string } } },
      download_url: { type: :string }, created_at: { type: :string, format: "date-time" }, updated_at: { type: :string, format: "date-time" },
      deleted: { type: :boolean, description: "Tombstone: only id, deleted, removed_at and updated_at are present" },
      removed_at: { type: :string, format: "date-time" }
    }
  }

  path "/api/v1/books" do
    get "List books" do
      tags "Books"
      description <<~TEXT
        Without `updated_since`, only ready, non-removed books are listed. With it, every book changed after that time is listed:
        full records for any status (`pending` and `failed` books carry their `status` so clients can show or ignore them) and
        tombstones (`deleted: true`) for removed books. Store `meta.server_time` of the first page as the next `updated_since`.
      TEXT
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :updated_since, in: :query, type: :string, format: "date-time", required: false
      parameter name: :cursor, in: :query, type: :string, required: false, description: "Opaque, from meta.next_cursor"
      parameter name: :per_page, in: :query, type: :integer, required: false, description: "Default 100, clamped to 1..500"
      parameter name: :library_id, in: :query, type: :integer, required: false
      parameter name: :"If-None-Match", in: :header, type: :string, required: false, description: "ETag of a previous response"

      let(:"If-None-Match") { nil }
      let(:updated_since) { nil }
      let(:cursor) { nil }
      let(:per_page) { nil }
      let(:library_id) { nil }

      response "200", "a page of books" do
        schema type: :object, required: %w[ data meta ], properties: {
          data: { type: :array, items: book_schema },
          meta: { type: :object, required: %w[ next_cursor per_page server_time ],
                  properties: { next_cursor: { type: :string, nullable: true }, per_page: { type: :integer }, server_time: { type: :string, format: "date-time" } } }
        }

        before { create(:book, library: library, status: "pending") }

        run_test! do |response|
          body = response.parsed_body
          expect(body["data"].pluck("id")).to eq([ book.id ])
          expect(body["data"].first).to include("title" => "Café Society", "format" => "epub", "cover" => nil, "series" => nil,
                                                "download_url" => download_api_v1_book_url(book))
          expect(body["meta"]).to include("next_cursor" => nil, "per_page" => 100)
          expect(response.headers).to include("ETag", "Last-Modified")
        end
      end

      response "304", "nothing changed since the ETag" do
        let(:"If-None-Match") do
          get "/api/v1/books", headers: headers
          response.headers["ETag"]
        end

        run_test! { |response| expect(response.body).to be_empty }
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/error"
        let(:Authorization) { "Bearer nope" } # rubocop:disable RSpec/VariableName

        run_test!
      end

      response "422", "invalid updated_since or cursor" do
        schema "$ref" => "#/components/schemas/error"
        let(:updated_since) { "yesterday-ish" }

        run_test! do |response|
          expect(response.parsed_body["error"]["code"]).to eq("invalid_updated_since")
          [ { updated_since: 1.day.from_now.iso8601 }, { cursor: "tampered" } ].each do |params|
            get "/api/v1/books", params: params, headers: headers
            expect(response).to have_http_status(:unprocessable_content)
          end
        end
      end

      response "429", "rate limited (600 per minute)" do
        schema "$ref" => "#/components/schemas/error"

        before { allow(Api::V1::BooksController.cache_store).to receive(:increment).and_return(601) }

        run_test! { |response| expect(response.parsed_body.dig("error", "code")).to eq("rate_limited") }
      end
    end
  end

  describe "incremental sync" do
    let!(:other) { create(:book, library: library, status: "ready", relative_path: "other.epub") }

    def ids(params = {})
      get "/api/v1/books", params: params, headers: headers
      response.parsed_body["data"].pluck("id")
    end

    it "orders by updated_at then id and returns only books changed after updated_since", :aggregate_failures do
      book.update_columns(updated_at: 3.hours.ago)
      other.update_columns(updated_at: 1.hour.ago)
      expect(ids).to eq([ book.id, other.id ])
      expect(ids(updated_since: 2.hours.ago.iso8601(3))).to eq([ other.id ])
      expect(ids(updated_since: 2.hours.ago.iso8601(3), library_id: library.id + 1)).to be_empty
    end

    it "returns removed books as tombstones, and full records again once restored", :aggregate_failures do
      since = 1.minute.ago.iso8601(3)
      Book.where(id: book.id).update_all(status: "missing", removed_at: Time.current, updated_at: Time.current)
      expect(ids).to eq([ other.id ])
      get "/api/v1/books", params: { updated_since: since }, headers: headers
      tombstone = response.parsed_body["data"].find { _1["id"] == book.id }
      expect(tombstone.keys).to contain_exactly("id", "deleted", "removed_at", "updated_at")
      expect(tombstone["deleted"]).to be true
      book.reload.update!(status: "ready", removed_at: nil)
      get "/api/v1/books", params: { updated_since: since }, headers: headers
      expect(response.parsed_body["data"].find { _1["id"] == book.id }).to include("title" => "Café Society")
    end

    it "lists pending and failed books only with updated_since, with their status", :aggregate_failures do
      failed = create(:book, library: library, status: "failed", relative_path: "failed.epub")
      expect(ids).not_to include(failed.id)
      get "/api/v1/books", params: { updated_since: 1.day.ago.iso8601 }, headers: headers
      expect(response.parsed_body["data"].find { _1["id"] == failed.id }["status"]).to eq("failed")
    end

    it "pages through books sharing one updated_at exactly once" do
      tied = Time.zone.parse("2026-01-01 12:00:00")
      extra = create_list(:book, 3, library: library, status: "ready")
      Book.update_all(updated_at: tied)
      seen = []
      cursor = nil
      loop do
        get "/api/v1/books", params: { per_page: 2, cursor: cursor }.compact, headers: headers
        seen += response.parsed_body["data"].pluck("id")
        cursor = response.parsed_body.dig("meta", "next_cursor")
        break unless cursor
      end
      expect(seen).to eq(([ book, other ] + extra).map(&:id).sort)
    end

    it "pages through books whose updated_at has sub-millisecond precision exactly once" do
      extra = create_list(:book, 4, library: library, status: "ready")
      ([ book, other ] + extra).each_with_index { |record, index| record.update_columns(updated_at: Time.zone.parse("2026-01-01 12:00:00") + Rational(index * 111_111 + 1, 1_000_000)) }
      seen = []
      cursor = nil
      loop do
        get "/api/v1/books", params: { per_page: 2, cursor: cursor }.compact, headers: headers
        seen += response.parsed_body["data"].pluck("id")
        cursor = response.parsed_body.dig("meta", "next_cursor")
        break unless cursor
      end
      expect(seen).to eq(([ book, other ] + extra).map(&:id))
    end

    it "clamps per_page" do
      get "/api/v1/books", params: { per_page: 0 }, headers: headers
      expect(response.parsed_body.dig("meta", "per_page")).to eq(1)
      get "/api/v1/books", params: { per_page: 9999 }, headers: headers
      expect(response.parsed_body.dig("meta", "per_page")).to eq(500)
    end

    it "serializes authors in position order, series, subjects and cover URLs without N+1", :aggregate_failures do
      series = Series.create!(name: "Saga")
      book.update!(series: series, series_position: 2)
      book.book_authors.create!(author: Author.create!(name: "Zed"), role: "author", position: 2)
      book.book_authors.create!(author: Author.create!(name: "Amy"), role: "editor", position: 1)
      book.tags << Tag.create!(name: "Poetry")
      create_cover(book)
      get "/api/v1/books", headers: headers
      item = response.parsed_body["data"].find { _1["id"] == book.id }
      expect(item["authors"].pluck("name")).to eq([ "Ada Lovelace", "Amy", "Zed" ])
      expect(item).to include("series" => { "id" => series.id, "name" => "Saga", "position" => 2.0 }, "subjects" => [ "Poetry" ])
      expect(item["cover"]).to eq("full_url" => cover_api_v1_book_url(book), "thumb_url" => cover_api_v1_book_url(book, size: "thumb"))
    end
  end

  path "/api/v1/books/{id}" do
    get "Show a book" do
      tags "Books"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, type: :integer

      let(:id) { book.id }

      response "200", "the book" do
        schema book_schema

        run_test! { |response| expect(response.parsed_body["id"]).to eq(book.id) }
      end

      response "200", "a removed book is a tombstone" do
        schema type: :object, required: %w[ id deleted removed_at updated_at ]
        before { Book.where(id: book.id).update_all(status: "missing", removed_at: Time.current) }

        run_test! { |response| expect(response.parsed_body).to include("id" => book.id, "deleted" => true) }
      end

      response "404", "unknown id" do
        schema "$ref" => "#/components/schemas/error"
        let(:id) { 0 }

        run_test!
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/error"
        let(:Authorization) { "Bearer nope" } # rubocop:disable RSpec/VariableName

        run_test!
      end
    end
  end

  path "/api/v1/books/{id}/download" do
    get "Download the original file" do
      tags "Books"
      description "Streams the original file; supports `Range` requests. Rate limited to 60 per minute."
      produces "application/epub+zip", "application/pdf", "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, type: :integer
      parameter name: :Range, in: :header, type: :string, required: false

      let(:id) { book.id }
      let(:Range) { nil } # rubocop:disable RSpec/VariableName

      response "200", "the file" do
        run_test! do |response|
          expect(response.headers["Content-Type"]).to start_with("application/epub+zip")
          expect(response.headers["Content-Length"].to_i).to eq(File.size(book.absolute_path))
          expect(response.headers["Content-Disposition"]).to start_with("attachment")
          expect(response.headers["Content-Disposition"]).to include("filename*=UTF-8''Caf%C3%A9%20Society%20-%20Ada%20Lovelace.epub")
          expect(response.body.b).to eq(File.binread(book.absolute_path))
        end
      end

      response "206", "a byte range" do
        let(:Range) { "bytes=0-9" } # rubocop:disable RSpec/VariableName

        run_test! do |response|
          expect(response.body.bytesize).to eq(10)
          expect(response.headers["Content-Range"]).to start_with("bytes 0-9/")
        end
      end

      response "404", "removed, or file missing on disk" do
        schema "$ref" => "#/components/schemas/error"

        before { FileUtils.rm(book.absolute_path) }

        run_test! do
          expect(response.parsed_body.dig("error", "code")).to eq("not_found")
          expect(ActiveJob::Base.queue_adapter.enqueued_jobs.pluck("job_class")).not_to include("BookAnalysisJob")
        end

        context "when the file is a symlink resolving outside the library" do # rubocop:disable RSpec/EmptyExampleGroup -- run_test! defines the example
          before { File.symlink(Pathname(Dir.mktmpdir).join("secret.epub").tap { |file| file.write("secret") }, book.absolute_path) }

          run_test!
        end
      end

      response "429", "rate limited (60 per minute)" do
        schema "$ref" => "#/components/schemas/error"

        before { allow(Api::V1::BooksController.cache_store).to receive(:increment).and_return(61) }

        run_test!
      end
    end
  end

  path "/api/v1/books/{id}/cover" do
    get "Cover image" do
      tags "Books"
      description "Redirects (302) to a signed image URL; cacheable for a day."
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, type: :integer
      parameter name: :size, in: :query, type: :string, enum: %w[ full thumb ], required: false

      let(:id) { book.id }
      let(:size) { nil }

      response "302", "redirect to the full image" do
        before { create_cover(book) }

        run_test! do |response|
          expect(response.location).to include("/rails/active_storage/blobs/proxy/")
          expect(response.headers["Cache-Control"]).to include("max-age=86400", "private")
        end
      end

      response "302", "redirect to the thumbnail" do
        let(:size) { "thumb" }

        before { create_cover(book) }

        run_test! { |response| expect(response.location).to include("/rails/active_storage/representations/proxy/") }
      end

      response "404", "the book has no cover" do
        schema "$ref" => "#/components/schemas/error"

        run_test!
      end

      response "422", "unknown size" do
        schema "$ref" => "#/components/schemas/error"
        let(:size) { "huge" }

        before { create_cover(book) }

        run_test!
      end
    end
  end
end
# rubocop:enable RSpec/ScatteredSetup, RSpec/MultipleMemoizedHelpers, RSpec/VariableName
