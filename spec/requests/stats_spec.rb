require "rails_helper"

RSpec.describe "Reading statistics" do
  let(:user) { create(:user) }
  let(:book) { create(:book, title: "Emma", status: "ready") }

  context "when signed out" do
    it "redirects to sign-in" do
      create(:user)
      get stats_path
      expect(response).to redirect_to(new_session_path)
      get stats_path(format: :csv)
      expect(response).to redirect_to(new_session_path)
    end
  end

  context "when signed in" do
    before { sign_in_as(user) }

    it "shows the empty state without any session" do
      get stats_path
      expect(response.body).to include("No reading recorded yet")
      expect(response.body).not_to include(stats_path(format: :csv))
    end

    ReadingStats::PERIODS.each do |period|
      it "renders the #{period} period with totals and the chart" do
        create(:reading_session, user: user, book: book, started_at: 1.day.ago, ended_at: 1.day.ago + 90.minutes, pages_read: 1234)
        get stats_path(period: period)

        expect(response).to have_http_status(:ok)
        expect(response.body).to include("1 h 30 min", "1,234", "Emma")
        expect(response.body).to include("<svg").and include('class="sr-sr-only"')
      end
    end

    it "never shows another user's reading" do
      create(:reading_session, user: user, book: book)
      other = create(:book, title: "Persuasion", status: "ready")
      create(:reading_session, book: other)
      get stats_path

      expect(response.body).to include("Emma")
      expect(response.body).not_to include("Persuasion")
    end

    describe "CSV" do
      let(:columns) { %w[ date book_title authors started_at ended_at minutes pages_read progress_delta device_name ] }

      it "downloads one row per session with the documented columns" do
        book.book_authors.create!(author: Author.create!(name: "Jane Austen"), role: "author")
        create(:reading_session, user: user, book: book, started_at: Time.utc(2026, 6, 1, 10), ended_at: Time.utc(2026, 6, 1, 10, 25),
          progress_delta: 0.0312, pages_read: 9, device_name: "Pixel 8")
        create(:reading_session, book: book)
        get stats_path(format: :csv)

        expect(response.media_type).to eq("text/csv")
        expect(response.headers["Content-Disposition"]).to match(/attachment; filename="snugread-reading-\d{4}-\d{2}-\d{2}\.csv"/)
        expect(response.body).to start_with("\uFEFF")
        rows = CSV.parse(response.body.delete_prefix("\uFEFF"), headers: true)
        expect(rows.headers).to eq(columns)
        expect(rows.size).to eq(1)
        expect(rows.first.to_h).to include("date" => "2026-06-01", "book_title" => "Emma", "authors" => "Jane Austen", "minutes" => "25",
          "pages_read" => "9", "progress_delta" => "0.0312", "device_name" => "Pixel 8")
      end

      it "prefixes formula-looking values" do
        evil = create(:book, title: "=HYPERLINK(\"http://example.com\")")
        create(:reading_session, user: user, book: evil, device_name: "@home")
        get stats_path(format: :csv)

        row = CSV.parse(response.body.delete_prefix("\uFEFF"), headers: true).first
        expect(row["book_title"]).to start_with("'=")
        expect(row["device_name"]).to eq("'@home")
      end
    end
  end
end
