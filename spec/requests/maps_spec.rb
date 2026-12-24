require "rails_helper"

RSpec.describe "Library map" do
  let(:user) { create(:user) }

  it "requires a signed-in user" do
    drawn_library
    create(:user)
    [ map_path, map_area_path(MapArea.first) ].each do |path|
      get path
      expect(response).to redirect_to(new_session_path)
    end
  end

  it "is hidden while there is none, menu entry included" do
    drawn_library
    sign_in_as(user)
    get stats_path
    expect(response.body).to include("Library map")

    Setting.instance.update!(reading_assistant: false)
    get stats_path
    expect(response.body).not_to include("Library map")
    [ map_path, map_area_path(MapArea.first) ].each do |path|
      get path
      expect(response).to have_http_status(:not_found)
    end
  end

  context "when signed in" do
    before do
      drawn_library
      sign_in_as(user)
    end

    it "says the same on the map and in the list" do
      user.read_statuses.create!(book: area("Whaling").typical.first, status: "read")
      create(:user).read_statuses.create!(book: area("Gardening").typical.first, status: "read")

      [ map_path, map_path(view: "list"), map_path(view: "nonsense") ].each do |path|
        get path
        page = Capybara.string(response.body)
        expect(page.find("#map_area_#{area("Whaling").id}")).to have_link("Whaling", href: map_area_path(area("Whaling"))).and have_text("8 books · 1 read")
        expect(page.find("#map_area_#{area("Gardening").id}")).to have_text("8 books").and have_no_text("read")
      end
    end

    it "shows the books of an area, by read status too, and the areas around it" do
      read = area("Whaling").typical.first
      user.read_statuses.create!(book: read, status: "read")
      get map_area_path(area("Whaling"))
      expect(Capybara.string(response.body)).to have_css(".sr-grid .sr-book", count: 8).and have_css("section .sr-area", count: 3)

      get map_area_path(area("Whaling"), status: "read")
      expect(Capybara.string(response.body)).to have_css(".sr-grid .sr-book", count: 1)
    end

    it "speaks French" do
      user.update!(locale: "fr")
      get map_path
      expect(response.body).to include("Carte de la bibliothèque")
    end
  end
end
