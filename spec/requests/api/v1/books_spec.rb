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

  path "/api/v1/books" do
    get "List books" do
      operationId "listBooks"
      tags "Books"
      description <<~TEXT
        Without `updated_since`, only ready, non-removed books are listed. With it, every book changed after that time is listed:
        full records for any status (`pending` and `failed` books carry their `status` so clients can show or ignore them) and
        tombstones (`deleted: true`) for removed books, those deleted for good included. Store `meta.server_time` of the first page as the next `updated_since`.
        A removed book can come back, restored or found again by a scan: hide what the user has on it, such as the progress, and
        keep it, because it is not listed again.
      TEXT
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :updated_since, in: :query, schema: { type: :string, format: "date-time" }, required: false
      parameter name: :cursor, in: :query, type: :string, required: false, description: "Opaque, from meta.next_cursor"
      parameter name: :per_page, in: :query, type: :integer, required: false, description: "Default 100, clamped to 1..500"
      parameter name: :library_id, in: :query, schema: { type: :integer, format: :int64 }, required: false
      parameter name: :"If-None-Match", in: :header, type: :string, required: false, description: "ETag of a previous response"

      let(:"If-None-Match") { nil }
      let(:updated_since) { nil }
      let(:cursor) { nil }
      let(:per_page) { nil }
      let(:library_id) { nil }

      response "200", "a page of books" do
        schema "$ref" => "#/components/schemas/BookList"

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
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" } # rubocop:disable RSpec/VariableName

        run_test!
      end

      response "422", "invalid updated_since or cursor" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:updated_since) { "yesterday-ish" }

        run_test! do |response|
          expect(response.parsed_body["error"]["code"]).to eq("invalid_updated_since")
          [ { updated_since: 1.day.from_now.iso8601 }, { cursor: "tampered" }, { cursor: [ "x" ] },
            { cursor: Pagy::B64.urlsafe_encode([ 1 ].to_json) } ].each do |params|
            get "/api/v1/books", params: params, headers: headers
            expect(response).to have_http_status(:unprocessable_content)
          end
        end
      end

      response "429", "rate limited (600 per minute)" do
        schema "$ref" => "#/components/schemas/ApiError"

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

    it "lists a book written before a sync but committed after it, then the same book again", :aggregate_failures do
      [ book, other ].each { _1.update_columns(updated_at: 1.hour.ago) }
      ids
      since = response.parsed_body.dig("meta", "server_time")
      other.update_columns(updated_at: 5.seconds.ago)

      expect(ids(updated_since: since)).to eq([ other.id ])
      listed = response.parsed_body
      expect(ids(updated_since: listed.dig("meta", "server_time"))).to eq([ other.id ])
      expect(response.parsed_body["data"]).to eq(listed["data"])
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

    it "lists books deleted for good as tombstones, in the same order and pages", :aggregate_failures do
      gone = create(:book, library: library)
      create(:book, library: create(:library)).destroy!
      travel_to(1.minute.from_now) { gone.destroy! }
      travel_to(2.minutes.from_now) do
        other.touch
        since = { updated_since: 90.seconds.ago.iso8601, library_id: library.id }
        expect(ids(since)).to eq([ gone.id, other.id ])
        expect(response.parsed_body["data"].first).to match("id" => gone.id, "deleted" => true, "removed_at" => String, "updated_at" => String)
        expect(ids(since.merge(per_page: 1))).to eq([ gone.id ])
        expect(ids(since.merge(per_page: 1, cursor: response.parsed_body.dig("meta", "next_cursor")))).to eq([ other.id ])
      end
    end

    it "keeps listing the books of a deleted library, for clients that filter by library" do
      library.destroy!
      expect(ids(updated_since: 1.minute.ago.iso8601, library_id: library.id)).to eq([ book.id, other.id ])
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
      expect(item["authors"].pluck("sort_name")).to eq([ "Lovelace, Ada", "Amy", "Zed" ])
      expect(item).to include("series" => { "id" => series.id, "name" => "Saga", "sort_name" => "Saga", "position" => 2.0 }, "subjects" => [ "Poetry" ],
                              "tags" => [ { "id" => Tag.sole.id, "name" => "Poetry" } ])
      expect(item["cover"]).to eq("full_url" => cover_api_v1_book_url(book, v: book.cover.blob_id), "medium_url" => cover_api_v1_book_url(book, size: "medium", v: book.cover.blob_id),
                                  "thumb_url" => cover_api_v1_book_url(book, size: "thumb", v: book.cover.blob_id))
    end

    it "gives the names authors and series are sorted by, from the file when it has one", :aggregate_failures do
      book.update!(series: Series.for_name("Les Rougon-Macquart"))
      book.book_authors.create!(author: Author.for_name("Ludwig van Beethoven", sort_name: "Beethoven, Ludwig van"), role: "author", position: 1)
      item = -> { get("/api/v1/books/#{book.id}", headers: headers) && response.parsed_body }
      expect(item.call["authors"].pluck("sort_name")).to eq([ "Lovelace, Ada", "Beethoven, Ludwig van" ])
      expect(item.call.dig("series", "sort_name")).to eq("Rougon-Macquart")
    end

    it "gives the reading time the `length` filter and the `reading_time` sort use" do
      book.update!(word_count: 30_000)
      get "/api/v1/books/#{book.id}", headers: headers
      expect(response.parsed_body["estimated_reading_minutes"]).to eq(120)
    end

    it "sends the books again to a client with an ETag, once an update of the server changed their fields", :aggregate_failures do
      %W[ /api/v1/books /api/v1/books/#{book.id} ].each do |path|
        get path, headers: headers
        known = headers.merge("If-None-Match" => response.headers["ETag"], "If-Modified-Since" => response.headers["Last-Modified"])
        get path, headers: known
        expect(response).to have_http_status(:not_modified)
        allow(ActionView::Digestor).to receive(:digest).and_return("other fields")
        get path, headers: known
        expect(response).to have_http_status(:ok)
        allow(ActionView::Digestor).to receive(:digest).and_call_original
      end
    end

    it "follows the partials of a book in its ETag" do
      templates = ActionView::LookupContext.new([ Rails.root.join("app/views").to_s ], {}, [])
      expect(ActionView::Digestor.tree("api/v1/books/index", templates).to_dep_map.to_s).to include("api/v1/books/book", "api/v1/shared/cover")
    end
  end

  path "/api/v1/books/{id}" do
    get "Show a book" do
      operationId "getBook"
      tags "Books"
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }

      let(:id) { book.id }

      response "200", "the book, or a tombstone once removed" do
        schema "$ref" => "#/components/schemas/Book"

        run_test! do |response|
          expect(response.parsed_body["id"]).to eq(book.id)
          documented = RSpec.configuration.openapi_specs.dig("v1/swagger.yaml", :components, :schemas, :Book, :properties).keys.map(&:to_s)
          expect(response.parsed_body.keys).to match_array(documented - %w[ deleted removed_at ])
        end
      end

      response "200", "a removed book is a tombstone", document: false do
        schema "$ref" => "#/components/schemas/Book"
        before { Book.where(id: book.id).update_all(status: "missing", removed_at: Time.current) }

        run_test! { |response| expect(response.parsed_body).to match("id" => book.id, "deleted" => true, "removed_at" => String, "updated_at" => String) }
      end

      response "404", "unknown id" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:id) { 0 }

        run_test!
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" } # rubocop:disable RSpec/VariableName

        run_test!
      end
    end
  end

  # Set as raw content: rswag validates a response `schema` by parsing the body as JSON.
  binary = { "*/*" => { schema: { type: :string, format: :binary } } }

  path "/api/v1/books/{id}/download" do
    get "Download the original file" do
      operationId "downloadBook"
      tags "Books"
      description "Streams the original file; supports `Range` requests. Rate limited to 60 per minute."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }
      parameter name: :Range, in: :header, type: :string, required: false

      let(:id) { book.id }
      let(:Range) { nil } # rubocop:disable RSpec/VariableName

      response "200", "the file" do
        metadata[:response][:content] = binary
        run_test! do |response|
          expect(response.headers["Content-Type"]).to start_with("application/epub+zip")
          expect(response.headers["Content-Length"].to_i).to eq(File.size(book.absolute_path))
          expect(response.headers["Content-Disposition"]).to start_with("attachment")
          expect(response.headers["Content-Disposition"]).to include("filename*=UTF-8''Caf%C3%A9%20Society%20-%20Ada%20Lovelace.epub")
          expect(response.body.b).to eq(File.binread(book.absolute_path))
        end
      end

      response "206", "a byte range" do
        metadata[:response][:content] = binary
        let(:Range) { "bytes=0-9" } # rubocop:disable RSpec/VariableName

        run_test! do |response|
          expect(response.body.bytesize).to eq(10)
          expect(response.headers["Content-Range"]).to start_with("bytes 0-9/")
        end
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" } # rubocop:disable RSpec/VariableName

        run_test!
      end

      response "404", "removed, or file missing on disk" do
        schema "$ref" => "#/components/schemas/ApiError"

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
        schema "$ref" => "#/components/schemas/ApiError"

        before { allow(Api::V1::BooksController.cache_store).to receive(:increment).and_return(61) }

        run_test!
      end
    end
  end

  path "/api/v1/books/{id}/cover" do
    get "Cover image" do
      operationId "getBookCover"
      tags "Books"
      description "Redirects (302) to a signed image URL; cacheable for a day."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :id, in: :path, schema: { type: :integer, format: :int64 }
      parameter name: :size, in: :query, schema: { type: :string, enum: %w[ full medium thumb ] }, required: false,
                description: "Default full, the original image. `medium` fits in 400x600 pixels and `thumb` in 200x300, both WebP."

      let(:id) { book.id }
      let(:size) { nil }

      response "302", "redirect to the image" do
        before { create_cover(book) }

        run_test! do |response|
          expect(response.location).to include("/rails/active_storage/blobs/proxy/")
          expect(response.headers["Cache-Control"]).to include("max-age=86400", "private")
        end
      end

      %w[ thumb medium ].each do |name|
        response "302", "redirect to the #{name} size", document: false do
          let(:size) { name }

          before { create_cover(book) }

          run_test! { |response| expect(response.location).to eq(rails_storage_proxy_url(book.cover.variant(name.to_sym))) }
        end
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" } # rubocop:disable RSpec/VariableName

        run_test!
      end

      response "404", "the book has no cover" do
        schema "$ref" => "#/components/schemas/ApiError"

        run_test!
      end

      response "422", "unknown size" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:size) { "huge" }

        before { create_cover(book) }

        run_test!
      end
    end
  end
end
# rubocop:enable RSpec/ScatteredSetup, RSpec/MultipleMemoizedHelpers, RSpec/VariableName
