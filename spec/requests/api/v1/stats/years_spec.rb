require "swagger_helper"
# rubocop:disable RSpec/EmptyExampleGroup, RSpec/MultipleMemoizedHelpers, RSpec/ScatteredSetup, RSpec/VariableName -- rswag response groups each need their own setup

RSpec.describe "API v1 years in reading", :library_roots do
  let(:user) { create(:user) }
  let(:plaintext) { ApiToken.generate(user: user, name: "spec").last }
  let(:Authorization) { "Bearer #{plaintext}" }
  let(:headers) { { "Authorization" => "Bearer #{plaintext}" } }
  let(:emma) { create(:book, title: "Emma", status: "ready") }
  let(:untitled) { create(:book, title: nil, relative_path: "Austen/Persuasion.epub", status: "ready") }
  let(:marked) { create(:book, title: "Ghosts", status: "ready") }
  let(:jane) { Author.for_name("Jane Austen") }

  before do
    travel_to Time.utc(2026, 6, 15, 12)
    emma.book_authors.create!(author: jane, role: "author")
    read(emma, Time.utc(2026, 3, 1, 20), 90.minutes, finished: true)
    read(untitled, Time.utc(2026, 3, 2, 12), 10.minutes)
    read(emma, Time.utc(2024, 3, 1, 12), 30.minutes)
    create(:read_status, user: user, book: marked, status: :read, finished_at: Time.utc(2026, 4, 1))
    read(create(:book, title: "Theirs"), Time.utc(2025, 3, 1, 12), 5.hours, user: create(:user))
  end

  def read(book, started_at, duration, user: self.user, **attributes)
    create(:reading_session, user: user, book: book, started_at: started_at, ended_at: started_at + duration, **attributes)
  end

  path "/api/v1/stats/years" do
    get "List the years of reading of the current user" do
      operationId "listReadingYears"
      tags "Statistics"
      description "The years with reading time or books marked as read, latest first."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :time_zone, in: :query, type: :string, required: false, description: "IANA name, such as Europe/Paris: where days, evenings and years begin. Default the server's, UTC"
      let(:time_zone) { nil }

      response "200", "the years" do
        schema "$ref" => "#/components/schemas/ReadingYearList"

        run_test! do |response|
          expect(response.parsed_body).to eq("data" => [ { "year" => 2026, "current" => true }, { "year" => 2024, "current" => false } ])
        end
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "422", "unknown time zone" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:time_zone) { "Nowhere/Land" }

        run_test! { |response| expect(response.parsed_body.dig("error", "details")).to eq("time_zone" => [ "is invalid" ]) }
      end
    end
  end

  path "/api/v1/stats/years/{year}" do
    get "One year of reading of the current user" do
      operationId "getReadingYear"
      tags "Statistics"
      description "The figures of the web page, with the definitions of the statistics. The current year always exists, even empty."
      produces "application/json"
      security [ { bearer: [] } ]
      parameter name: :year, in: :path, type: :integer, description: "Four digits"
      parameter name: :time_zone, in: :query, type: :string, required: false, description: "IANA name, such as Europe/Paris: where days, evenings and years begin. Default the server's, UTC"
      let(:year) { 2026 }
      let(:time_zone) { nil }

      response "200", "the year" do
        schema "$ref" => "#/components/schemas/ReadingYear"

        run_test! do |response|
          austen = [ { "id" => jane.id, "name" => "Jane Austen", "sort_name" => "Austen, Jane", "role" => "author" } ]
          expect(response.parsed_body).to eq(
            "year" => 2026, "current" => true, "seconds" => 6000, "books_count" => 2, "books_finished" => 1,
            "longest_evening" => { "date" => "2026-03-01", "seconds" => 5400, "books" => [ { "id" => emma.id, "title" => "Emma", "authors" => austen, "cover" => nil } ] },
            "authors" => [ { "id" => jane.id, "name" => "Jane Austen", "sort_name" => "Austen, Jane", "seconds" => 5400 } ],
            "finished" => [ { "id" => emma.id, "title" => "Emma", "authors" => austen, "cover" => nil, "finished_on" => "2026-03-01" } ],
            "also_read_count" => 1, "also_read" => [ { "id" => untitled.id, "title" => "Persuasion", "authors" => [], "cover" => nil } ],
            "marked_read_count" => 1, "marked_read" => [ { "id" => marked.id, "title" => "Ghosts", "authors" => [], "cover" => nil } ]
          )
        end

        it "is empty for a current year without reading, and in the zone asked for" do
          read(emma, Time.utc(2025, 12, 31, 23, 30), 30.minutes)
          get "/api/v1/stats/years/2025", params: { time_zone: "Europe/Paris" }, headers: headers
          expect(response).to have_http_status(:not_found)
          get "/api/v1/stats/years/2025", headers: headers
          expect(response.parsed_body).to include("seconds" => 1800, "longest_evening" => a_hash_including("date" => "2025-12-31"))

          user.reading_sessions.delete_all
          user.read_statuses.delete_all
          get "/api/v1/stats/years/2026", headers: headers
          expect(response.parsed_body).to include("seconds" => 0, "longest_evening" => nil, "finished" => [], "authors" => [])
        end
      end

      response "401", "missing or invalid token" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:Authorization) { "Bearer nope" }

        run_test!
      end

      response "404", "a year without reading, other users' reading included" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:year) { 2025 }

        run_test!
      end

      response "422", "unknown time zone" do
        schema "$ref" => "#/components/schemas/ApiError"
        let(:time_zone) { "Nowhere/Land" }

        run_test!
      end
    end
  end
end
# rubocop:enable RSpec/EmptyExampleGroup, RSpec/MultipleMemoizedHelpers, RSpec/ScatteredSetup, RSpec/VariableName
