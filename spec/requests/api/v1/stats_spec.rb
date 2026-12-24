require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/MultipleMemoizedHelpers, RSpec/ScatteredSetup, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 stats", :library_roots do
  let(:user) { create(:user) }
  let(:plaintext) { ApiToken.generate(user: user, name: "spec").last }
  let(:Authorization) { "Bearer #{plaintext}" }
  let(:headers) { { "Authorization" => "Bearer #{plaintext}" } }
  let(:emma) { create(:book, title: "Emma", status: "ready") }
  let(:untitled) { create(:book, title: nil, relative_path: "Austen/Persuasion.epub", status: "ready") }
  let(:others_book) { create(:book, title: "Theirs", status: "ready") }

  before do
    travel_to Time.zone.local(2026, 6, 15, 12)
    read(emma, 1.day.ago, 90.minutes, pages_read: 40, finished: true)
    read(emma, 2.months.ago, 30.minutes, pages_read: 5)
    read(untitled, 2.days.ago, 10.minutes, pages_read: 3)
    read(others_book, 1.day.ago, 5.hours, user: create(:user))
  end

  def read(book, started_at, duration, user: self.user, **attributes)
    create(:reading_session, user: user, book: book, started_at: started_at, ended_at: started_at + duration, **attributes)
  end

  path "/api/v1/stats" do
    get "Reading statistics of the current user" do
      operationId "getReadingStats"
      tags "Statistics"
      description "The figures of the web page. Days and months are those of `time_zone`."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :period, in: :query, schema: { "$ref" => "#/components/schemas/StatsPeriod" }, required: false, description: "Default month"
      let(:period) { nil }
      parameter name: :time_zone, in: :query, type: :string, required: false, description: "IANA name, such as Europe/Paris: where days, evenings and years begin. Default the server's, UTC"
      let(:time_zone) { nil }

      response "200", "the statistics" do
        schema "$ref" => "#/components/schemas/ReadingStats"

        run_test! do |response|
          expect(response.parsed_body.except("buckets")).to eq(
            "period" => "month", "books_finished" => 1, "seconds" => 6000, "pages" => 43, "streak" => 2, "granularity" => "day"
          )
          expect(response.parsed_body["buckets"].size).to eq(30)
          expect(response.parsed_body["buckets"].last(3)).to eq(
            [ { "date" => "2026-06-13", "seconds" => 600 }, { "date" => "2026-06-14", "seconds" => 5400 }, { "date" => "2026-06-15", "seconds" => 0 } ]
          )
        end

        it "matches the shared statistics for every period", :aggregate_failures do
          ReadingStats::PERIODS.each do |period|
            stats = ReadingStats.new(user: user, period: period)
            get "/api/v1/stats", params: { period: period }, headers: headers
            expect(response.parsed_body).to eq(
              "period" => period, "books_finished" => stats.books_finished, "seconds" => stats.seconds, "pages" => stats.pages, "streak" => stats.streak,
              "granularity" => stats.granularity.to_s, "buckets" => stats.buckets.map { |bucket| { "date" => bucket.date.iso8601, "seconds" => bucket.seconds } }
            )
          end
        end

        it "counts the days of the time zone asked for" do
          get "/api/v1/stats", params: { time_zone: "Pacific/Kiritimati" }, headers: headers
          expect(response.parsed_body["buckets"].last(2)).to eq([ { "date" => "2026-06-15", "seconds" => 5400 }, { "date" => "2026-06-16", "seconds" => 0 } ])
        end

        it "ignores a user id" do
          get "/api/v1/stats", params: { user_id: others_book.reading_sessions.first.user_id }, headers: headers
          expect(response.parsed_body["seconds"]).to eq(6000)
        end
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "422", "unknown period or time zone" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:period) { "decade" }

        run_test! do
          expect(response.parsed_body.dig("error", "details")).to eq("period" => [ "is invalid" ])
          get "/api/v1/stats", params: { time_zone: "Nowhere/Land" }, headers: headers
          expect(response.parsed_body.dig("error", "details")).to eq("time_zone" => [ "is invalid" ])
        end
      end
    end
  end

  path "/api/v1/stats/books" do
    get "List the books read in a period" do
      operationId "listReadBooks"
      tags "Statistics"
      description "Most reading time first."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :period, in: :query, schema: { "$ref" => "#/components/schemas/StatsPeriod" }, required: false, description: "Default month"
      let(:period) { nil }
      parameter name: :time_zone, in: :query, type: :string, required: false, description: "IANA name, such as Europe/Paris: where days, evenings and years begin. Default the server's, UTC"
      let(:time_zone) { nil }
      parameter name: :cursor, in: :query, type: :string, required: false, description: "Opaque, from meta.next_cursor"
      parameter name: :per_page, in: :query, type: :integer, required: false, description: "Default 100, clamped to 1..500"
      let(:cursor) { nil }
      let(:per_page) { nil }

      response "200", "a page of books" do
        schema "$ref" => "#/components/schemas/ReadBookList"
        before { emma.book_authors.create!(author: Author.for_name("Jane Austen"), role: "author") }

        run_test! do |response|
          expect(response.parsed_body["data"]).to eq(
            [ { "id" => emma.id, "title" => "Emma", "cover" => nil, "seconds" => 5400,
                "authors" => [ { "id" => emma.authors.first.id, "name" => "Jane Austen", "sort_name" => "Austen, Jane", "role" => "author" } ] },
              { "id" => untitled.id, "title" => "Persuasion", "authors" => [], "cover" => nil, "seconds" => 600 } ]
          )
        end

        it "follows the period and still lists a removed book" do
          emma.update_columns(status: "missing", removed_at: Time.current)
          get "/api/v1/stats/books", params: { period: "year" }, headers: headers
          expect(response.parsed_body["data"].pluck("title", "seconds")).to eq([ [ "Emma", 7200 ], [ "Persuasion", 600 ] ])
        end

        it "pages with the cursor", :aggregate_failures do
          get "/api/v1/stats/books", params: { per_page: 1 }, headers: headers
          expect(response.parsed_body["data"].pluck("id")).to eq([ emma.id ])
          get "/api/v1/stats/books", params: { per_page: 1, cursor: response.parsed_body.dig("meta", "next_cursor") }, headers: headers
          expect(response.parsed_body["data"].pluck("id")).to eq([ untitled.id ])
          expect(response.parsed_body.dig("meta", "next_cursor")).to be_nil
        end
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "422", "unknown period or time zone, or invalid cursor" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:cursor) { "tampered" }

        run_test! do
          expect(response.parsed_body.dig("error", "code")).to eq("invalid_cursor")
          get "/api/v1/stats/books", params: { period: "decade" }, headers: headers
          expect(response.parsed_body.dig("error", "details")).to eq("period" => [ "is invalid" ])
        end
      end
    end
  end

  path "/api/v1/stats/export" do
    get "Export the reading sessions as CSV" do
      operationId "exportReadingSessions"
      tags "Statistics"
      description "Every session of the current user, one row each, whatever the period. UTF-8 with a byte order mark."
      parameter name: :time_zone, in: :query, type: :string, required: false, description: "IANA name, such as Europe/Paris: where days, evenings and years begin. Default the server's, UTC"
      let(:time_zone) { nil }
      # Errors are JSON; the CSV is set as raw content, since rswag validates a response `schema` by parsing the body as JSON.
      produces "application/json"
      security [ { bearer: [] } ]

      response "200", "the CSV file" do
        metadata[:response][:content] = { "text/csv" => { schema: { type: :string, format: :binary } } }

        run_test! do |response|
          expect(response.media_type).to eq("text/csv")
          expect(response.headers["Content-Disposition"]).to include('attachment; filename="snugread-reading-2026-06-15.csv"')
          expect(CSV.parse(response.body.delete_prefix("\uFEFF"), headers: true).pluck("book_title")).to contain_exactly("Emma", "Emma", nil)
        end

        it "is the file of the web export" do
          get "/api/v1/stats/export", headers: headers
          exported = response.body
          sign_in_as(user)
          get stats_path(format: :csv)
          expect(response.body).to eq(exported)
        end
      end

      response "422", "unknown time zone" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:time_zone) { "Nowhere/Land" }

        run_test!
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/MultipleMemoizedHelpers, RSpec/ScatteredSetup, RSpec/VariableName
