require "rails_helper"

RSpec.describe "Year in reading" do
  let(:user) { create(:user) }
  let(:emma) { create(:book, title: "Emma", status: "ready") }

  around { |example| travel_to(Time.utc(2026, 12, 24, 12)) { example.run } }

  def read(at, book: emma, user: self.user, minutes: 80, **attributes)
    create(:reading_session, user: user, book: book, started_at: at, ended_at: at + minutes.minutes, **attributes)
  end

  def text = Nokogiri::HTML(response.body).at("main").text.squish

  it "is for signed-in users" do
    user
    [ stats_years_path, stats_year_path(2026) ].each do |path|
      get path
      expect(response).to redirect_to(new_session_path)
    end
  end

  context "when signed in" do
    before { sign_in_as(user) }

    it "opens on the latest year with something to show, or on the current one" do
      get stats_years_path
      expect(response).to redirect_to(stats_year_path(2026))

      read(Time.utc(2024, 3, 1, 20))
      get stats_years_path
      expect(response).to redirect_to(stats_year_path(2024))
    end

    it "invites to read when the current year is empty, and has no page for other empty years" do
      get stats_year_path(2026)
      expect(text).to include("Nothing in 2026 yet")

      [ 2025, 2027, "0000" ].each do |year|
        get stats_year_path(year)
        expect(response).to have_http_status(:not_found)
      end
    end

    it "tells the year without ever saying what was not done" do
      read(Time.utc(2026, 8, 3, 20))
      get stats_year_path(2026)

      expect(text).to include("1 h 20 min with one book", "1 h 20 min on August 3, with Emma", "So far, up to December 24", "Read in 2026")
      expect(text).not_to match(/\b0\b|finished in 2026/i)
      expect(response.body).not_to include('class="sr-tabs"')
    end

    it "shelves the finished books and links the other years" do
      read(Time.utc(2026, 8, 3, 20), finished: true)
      read(Time.utc(2025, 8, 3, 20))
      get stats_year_path(2026)

      expect(text).to include("1 h 20 min with one book, finished", "Finished in 2026")
      expect(response.body).to include(stats_year_path(2025), book_path(emma))
    end

    it "names a book in the trash without linking to it" do
      read(Time.utc(2026, 8, 3, 20), finished: true)
      emma.update_columns(removed_at: Time.current)
      get stats_year_path(2026)

      expect(text).to include("Emma")
      expect(response.body).not_to include(book_path(emma))
    end

    it "gives the poster only what the page says" do
      read(Time.utc(2026, 8, 3, 20), finished: true)
      get stats_year_path(2026)
      data = Nokogiri::HTML(response.body).at(".sr-poster")

      expect(JSON.parse(data["data-year-poster-lines-value"])).to eq([ "1 h 20 min with one book, finished", "Longest evening: 1 h 20 min on August 3, with Emma" ])
      expect(JSON.parse(data["data-year-poster-covers-value"])).to eq([ { "src" => nil, "title" => "Emma", "color" => emma.id % 6 + 1 } ])
      expect(data["data-year-poster-title-value"]).to eq("My year in reading, so far")
      expect(response.body).not_to include("data-year-poster-user")
    end

    it "never shows another user's reading" do
      read(Time.utc(2026, 8, 3, 20), user: create(:user))
      get stats_year_path(2026)
      expect(text).not_to include("Emma")
    end

    it "follows the time zone of the browser, as the statistics do" do
      read(Time.utc(2026, 1, 1, 4), minutes: 60) # 20:00 on December 31 in Los Angeles
      cookies[:time_zone] = "America/Los_Angeles"
      get stats_year_path(2025)
      expect(text).to include("1 h 00 min on December 31, with Emma")
      get stats_path(period: "year")
      expect(text).not_to include("1 h 00 min")

      cookies[:time_zone] = "Nowhere/Land"
      get stats_year_path(2025)
      expect(response).to have_http_status(:not_found)
    end

    it "knows the older zone names that browsers send" do
      expect(ActiveSupport::TimeZone["Asia/Calcutta"]).to be_present
      expect(TZInfo::DataSource.get).to be_a(TZInfo::DataSources::RubyDataSource) # the gem, whatever the system ships
    end

    it "speaks French" do
      user.update!(locale: "fr")
      read(Time.utc(2026, 8, 3, 20), finished: true)
      get stats_year_path(2026)
      expect(text).to include("1 h 20 min avec 1 livre, terminé", "1 h 20 min le 3 août, avec Emma", "Terminés en 2026")

      read(Time.utc(2025, 1, 1, 20))
      get stats_year_path(2025)
      expect(text).to include("1 h 20 min le 1er janvier, avec Emma")
    end
  end
end
