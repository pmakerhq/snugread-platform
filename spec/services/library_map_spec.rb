require "rails_helper"

RSpec.describe LibraryMap do
  let(:user) { create(:user) }
  let(:library) { create(:library) }
  let(:subjects) { { "A whale" => "Whaling -- Fiction", "A murder" => "Fiction / Detective / General", "A wedding" => "Love stories", "A rocket to Mars" => "PR6000" } }

  before { use_embeddings }

  # Books of four kinds, their vectors and, for some, a subject.
  def add_books(count, kinds = subjects.keys)
    count.times do |index|
      about = kinds[index % kinds.size]
      book = create(:book, library:, status: "ready", title: "#{about}, volume #{Book.count + 1}", search_indexed_at: Time.current)
      book.tags << Tag.for_name(subjects[about])
    end
    BookMeaning.describe(BookMeaning.missing.to_a)
  end

  def kinds(area) = area.books.map { it.title.split(",").first }.uniq
  def layout = MapArea.order(:position).map { [ it.id, it.position, it.name, it.books.ids.sort ] }

  it "puts books about the same things together and names them after their subjects" do
    add_books(32)
    described_class.refresh

    expect(MapArea.count).to eq(4)
    expect(MapArea.all.map { kinds(it) }).to match_array(subjects.keys.map { [ it ] })
    expect(MapArea.pluck(:subjects)).to contain_exactly([ "Whaling" ], [ "Detective" ], [ "Love stories" ], [])
    expect(MapArea.all.find { it.subjects.empty? }).to have_attributes(name: a_string_matching(/\AAround “A rocket to Mars, volume \d+”\z/))
  end

  it "stays the same from one visit to the next, and only takes new books in" do
    add_books(32)
    described_class.refresh
    before = layout
    described_class.refresh
    expect(layout).to eq(before)

    add_books(2, [ "A whale" ])
    described_class.refresh
    expect(layout.map { it.first(3) }).to eq(before.map { it.first(3) })
    expect(MapArea.all.find { it.name == "Whaling" }.books.count).to eq(10)
  end

  it "is drawn again from where it was once the library has grown a lot" do
    add_books(32)
    described_class.refresh
    before = layout.map { it.first(2) }
    add_books(16)
    described_class.refresh

    expect(layout.map { it.first(2) }.first(4)).to eq(before)
    expect(MapArea.sum(:drawn_books)).to eq(48)
  end

  it "starts again with another model, and leaves when few books are left" do
    add_books(32)
    described_class.refresh
    ENV["OLLAMA_EMBED_MODEL"] = "other"
    described_class.refresh
    expect(MapArea.count).to eq(0)

    BookMeaning.describe(BookMeaning.missing.to_a)
    described_class.refresh
    expect(MapArea.sum(:drawn_books)).to eq(32)

    Book.limit(20).update_all(status: "missing")
    described_class.refresh
    expect(MapArea.count).to eq(0)
  end

  it "says how many books of each area the user has read, and which areas are close" do
    add_books(32)
    described_class.refresh
    area = MapArea.order(:position).first
    user.read_statuses.create!(book: area.typical.first, status: "read")
    create(:user).read_statuses.create!(book: area.typical.last, status: "read")
    area.typical.second.update_columns(removed_at: Time.current)
    place = described_class.places(user).first

    expect(place).to have_attributes(area:, books_count: 7, read_count: 1, row: 0, column: 0)
    expect(place.books.size).to eq(4)
    expect(place.close_to).to match_array(MapArea.where.not(id: area.id))
  end
end
