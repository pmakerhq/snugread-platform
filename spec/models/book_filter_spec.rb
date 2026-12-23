require "rails_helper"

RSpec.describe BookFilter do
  def titles(filter) = filter.to_relation.pluck(:title)

  let(:novels) { create(:library) }
  let(:comics) { create(:library) }
  let(:hugo) { Author.create!(name: "Victor Hugo") }
  let(:dumas) { Author.create!(name: "Alexandre Dumas") }
  let(:saga) { Series.create!(name: "Saga") }

  before do
    # Reading time is computed on save: set the buckets afterwards.
    create(:book, library: novels, title: "Les Misérables", sort_title: "les miserables", language: "fr", format: "epub",
                  estimated_reading_minutes: 900, created_at: 40.days.ago).book_authors.create!(author: hugo)
    create(:book, library: novels, title: "Le Comte", sort_title: "le comte", language: "fr", format: "pdf",
                  estimated_reading_minutes: 400, series: saga, series_position: 1, created_at: 2.days.ago).book_authors.create!(author: dumas)
    create(:book, library: comics, title: "Emma", sort_title: "emma", language: "en", format: "cbz",
                  estimated_reading_minutes: 60, series: saga, series_position: 2, created_at: 1.day.ago)
    create(:book, library: novels, title: "Hidden", sort_title: "hidden", status: "missing")
    { "Les Misérables" => 900, "Le Comte" => 240, "Emma" => 60 }.each { |title, minutes| Book.find_by!(title: title).update_column(:estimated_reading_minutes, minutes) }
  end

  it "lists browsable books by title by default" do
    expect(titles(described_class.new)).to eq([ "Emma", "Le Comte", "Les Misérables" ])
  end

  it "lists failed books, which carry their Failed pill, unless a read status is asked" do
    create(:book, library: novels, title: "Broken", sort_title: "broken", status: "failed")
    expect(titles(described_class.new)).to eq([ "Broken", "Emma", "Le Comte", "Les Misérables" ])
    expect(described_class.new(status: "none").to_relation(create(:user)).pluck(:title)).not_to include("Broken")
  end

  it "filters by the read status of the given user" do
    user = create(:user)
    ReadStatus.create!(user: user, book: Book.find_by!(title: "Emma"), status: "read")
    expect(described_class.new(status: "read").to_relation(user).pluck(:title)).to eq([ "Emma" ])
    expect(described_class.new(status: "none").to_relation(user).pluck(:title)).to eq([ "Le Comte", "Les Misérables" ])
    expect(described_class.new(status: "bogus").status).to be_nil
    expect(described_class.new(status: "reading").to_params).to eq("status" => "reading")
  end

  it "filters by library, author, series, language, format and length" do # rubocop:disable RSpec/MultipleExpectations
    expect(titles(described_class.new(library_ids: [ comics.id ]))).to eq([ "Emma" ])
    expect(titles(described_class.new(author_id: hugo.id))).to eq([ "Les Misérables" ])
    expect(titles(described_class.new(series_id: saga.id, sort: "series"))).to eq([ "Le Comte", "Emma" ])
    expect(titles(described_class.new(language: "fr"))).to eq([ "Le Comte", "Les Misérables" ])
    expect(titles(described_class.new(formats: %w[ pdf cbz ]))).to eq([ "Emma", "Le Comte" ])
    expect(titles(described_class.new(length: "long"))).to eq([ "Les Misérables" ])
    expect(titles(described_class.new(length: "medium"))).to eq([ "Le Comte" ])
    expect(titles(described_class.new(length: "short"))).to eq([ "Emma" ])
  end

  it "filters by cover presence and added date" do # rubocop:disable RSpec/MultipleExpectations
    attach_cover(Book.find_by!(title: "Emma"))
    expect(titles(described_class.new(has_cover: "1"))).to eq([ "Emma" ])
    expect(titles(described_class.new(has_cover: "0"))).to eq([ "Le Comte", "Les Misérables" ])
    expect(titles(described_class.new(added_since: 3.days.ago.to_date.iso8601))).to eq([ "Emma", "Le Comte" ])
  end

  it "filters by an inclusive range of added dates" do # rubocop:disable RSpec/MultipleExpectations
    Book.find_by!(title: "Emma").update_column(:created_at, Time.zone.local(2026, 3, 10, 23, 59, 59))
    Book.find_by!(title: "Le Comte").update_column(:created_at, Time.zone.local(2026, 3, 11))
    Book.find_by!(title: "Les Misérables").update_column(:created_at, Time.zone.local(2026, 3, 1))
    expect(titles(described_class.new(added_until: "2026-03-10"))).to eq([ "Emma", "Les Misérables" ])
    expect(titles(described_class.new(added_since: "2026-03-10", added_until: "2026-03-10"))).to eq([ "Emma" ])
    expect(titles(described_class.new(added_since: "2026-03-11", added_until: "2026-03-01"))).to eq([])
  end

  it "filters by publication years and by tag" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
    Book.find_by!(title: "Emma").update_column(:published_on, "1815-12-31")
    Book.find_by!(title: "Les Misérables").update_column(:published_on, "1862-01-01")
    tag = Tag.create!(name: "Classic")
    Book.find_by!(title: "Emma").tags << tag

    expect(titles(described_class.new(published_from: "1815", published_to: "1815"))).to eq([ "Emma" ])
    expect(titles(described_class.new(published_from: 1816))).to eq([ "Les Misérables" ])
    expect(titles(described_class.new(published_to: 1862))).to eq([ "Emma", "Les Misérables" ])
    expect(titles(described_class.new(tag_id: tag.id))).to eq([ "Emma" ])
    expect(described_class.new(tag_id: 0)).to be_stale
    expect(described_class.new(published_from: "0", published_to: "12x").to_params).to eq({})
    expect(described_class.rejected_keys("published_from" => "10000", "published_to" => "1900", "added_until" => "soon")).to eq(%w[ added_until published_from ])
  end

  it "sorts by publication date, page count and file size, unknown values last" do # rubocop:disable RSpec/MultipleExpectations
    Book.find_by!(title: "Emma").update_columns(published_on: "1815-01-01", page_count: 500, file_size: 3)
    Book.find_by!(title: "Les Misérables").update_columns(published_on: "1862-01-01", page_count: 100, file_size: 1)
    Book.find_by!(title: "Le Comte").update_columns(published_on: nil, page_count: nil, file_size: 2)
    expect(titles(described_class.new(sort: "published"))).to eq([ "Emma", "Les Misérables", "Le Comte" ])
    expect(titles(described_class.new(sort: "published", direction: "desc"))).to eq([ "Les Misérables", "Emma", "Le Comte" ])
    expect(titles(described_class.new(sort: "pages"))).to eq([ "Les Misérables", "Emma", "Le Comte" ])
    expect(titles(described_class.new(sort: "size", direction: "desc"))).to eq([ "Emma", "Le Comte", "Les Misérables" ])
  end

  it "combines filters" do
    expect(titles(described_class.new(language: "fr", formats: [ "pdf" ], library_ids: [ novels.id ]))).to eq([ "Le Comte" ])
  end

  it "sorts by each key and direction" do # rubocop:disable RSpec/MultipleExpectations
    expect(titles(described_class.new(sort: "added"))).to eq([ "Emma", "Le Comte", "Les Misérables" ])
    expect(titles(described_class.new(sort: "added", direction: "asc"))).to eq([ "Les Misérables", "Le Comte", "Emma" ])
    expect(titles(described_class.new(sort: "author"))).to eq([ "Le Comte", "Les Misérables", "Emma" ])
    expect(titles(described_class.new(sort: "reading_time"))).to eq([ "Emma", "Le Comte", "Les Misérables" ])
    expect(titles(described_class.new(sort: "title", direction: "desc"))).to eq([ "Les Misérables", "Le Comte", "Emma" ])
  end

  it "drops unknown keys and coerces invalid values" do # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
    filter = described_class.new("sort" => "drop_table", "direction" => "sideways", "formats" => %w[ exe epub ], "length" => "huge",
                                 "added_since" => "2024-13-45", "library_ids" => [ "1", "x", { "a" => 1 } ], "author_id" => { "a" => 1 },
                                 "has_cover" => "maybe", "admin" => "1", "language" => [ "fr" ])
    expect(filter.to_params).to eq("formats" => [ "epub" ], "library_ids" => [ 1 ])
    expect(filter.to_relation.to_a).to be_empty.or(be_an(Array))
  end

  it "accepts a non-hash input" do
    expect(described_class.new("nonsense").to_params).to eq({})
  end

  it "round trips through to_params with only non-default values" do
    filter = described_class.new(language: "fr", formats: [ "epub" ], sort: "added", direction: "asc", added_since: "2025-01-02")
    expect(described_class.new(filter.to_params).to_params).to eq(filter.to_params)
    expect(filter.to_params).to eq("language" => "fr", "formats" => [ "epub" ], "sort" => "added", "direction" => "asc", "added_since" => "2025-01-02")
    expect(described_class.new.to_params).to eq({})
  end

  it "detects references to deleted records" do # rubocop:disable RSpec/MultipleExpectations
    expect(described_class.new(library_ids: [ novels.id ])).not_to be_stale
    expect(described_class.new(library_ids: [ 0 ])).to be_stale
    expect(described_class.new(author_id: 0)).to be_stale
    expect(described_class.new(series_id: 0)).to be_stale
  end

  it "names the keys whose value is invalid, blank ones aside" do
    valid = { "library_ids" => [ "1", 2, nil ], "formats" => %w[ epub ], "author_id" => "3", "has_cover" => false, "added_since" => "2026-01-31", "status" => "", "evil" => "1" }
    expect(described_class.rejected_keys(valid)).to eq([])
    invalid = { "library_ids" => [ 1, "x" ], "formats" => %w[ epub exe ], "author_id" => "3x", "series_id" => { "a" => 1 }, "has_cover" => "wat",
                "added_since" => "yesterday", "language" => "x" * 21, "sort" => "drop_table", "length" => [ "short" ] }
    expect(described_class.rejected_keys(invalid)).to match_array(invalid.keys)
  end
end
