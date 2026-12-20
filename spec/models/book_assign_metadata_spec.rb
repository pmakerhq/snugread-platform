require "rails_helper"

RSpec.describe Book, "#assign_metadata", :library_roots do
  subject(:book) { create(:book, library: create(:library)) }

  let(:cover) { { io: StringIO.new(EpubBuilder::PNG), filename: "cover.png", content_type: "image/png" } }
  let(:result) do
    Extractors::Result.new(
      title: "The Gate of Vale", series: "Chronicles of Vale", series_position: 2, language: "en", publisher: "Press",
      published_on: Date.new(1813, 1, 28), isbn: "9780306406157", description: "Plain", subjects: [ "Love", "England" ],
      authors: [ { name: "Zed Writer", sort_name: "Writer, Zed", role: "author" }, { name: "Ann Translator", sort_name: "Translator, Ann", role: "trl" } ],
      cover:
    )
  end

  it "writes fields, authors in order, series, tags and cover, and records the file source", :aggregate_failures do
    book.assign_metadata(result, source: "file")
    book.reload

    expect(book).to have_attributes(title: "The Gate of Vale", sort_title: "Gate of Vale", language: "en", publisher: "Press",
                                    published_on: Date.new(1813, 1, 28), isbn: "9780306406157", series_position: 2)
    expect(book.series.name).to eq("Chronicles of Vale")
    expect(book.authors.map(&:name)).to eq([ "Zed Writer", "Ann Translator" ])
    expect(book.book_authors.map(&:role)).to eq(%w[author trl])
    expect(book.tags.map(&:name)).to contain_exactly("Love", "England")
    expect(book.cover).to be_attached
    expect(book.metadata_sources.values.uniq).to eq([ "file" ])
    expect(book.metadata_sources.keys).to include("title", "authors", "series", "tags", "cover", "series_position")
    expect(book.cover.variant(:thumb).processed.image.content_type).to eq("image/webp")
    expect(book.cover.variant(:medium).processed).to be_present
  end

  it "is idempotent: no new records and no new cover blob" do
    book.assign_metadata(result, source: "file")
    cover[:io].rewind
    counts = -> { [ Author, Series, Tag, BookAuthor, BookTag, ActiveStorage::Blob ].map(&:count) }
    expect { book.assign_metadata(result, source: "file") }.not_to change(&counts)
  end

  it "shares authors, series and tags between books across spellings" do
    other = create(:book, library: book.library)
    book.assign_metadata(result, source: "file")
    other.assign_metadata(Extractors::Result.new(
      authors: [ { name: "ZED  writer", sort_name: nil, role: "author" } ], series: "chronicles of vale", subjects: [ "love" ]
    ), source: "file")

    expect(other.reload.authors).to eq([ book.authors.first ])
    expect(other.series).to eq(book.series)
    expect(other.tags).to eq([ Tag.find_by!(name: "Love") ])
  end

  it "never changes locked fields" do
    book.update!(title: "My Title", locked_fields: %w[title authors])
    book.assign_metadata(result, source: "file")

    expect(book.reload.title).to eq("My Title")
    expect(book.authors).to be_empty
    expect(book.metadata_sources).not_to include("title", "authors")
    expect(book.publisher).to eq("Press")
  end

  it "lets higher sources win and a source refresh itself" do
    book.assign_metadata(Extractors::Result.new(title: "From file"), source: "file")
    book.assign_metadata(Extractors::Result.new(title: "From Open Library", publisher: "OL"), source: "open_library")
    expect(book.reload).to have_attributes(title: "From file", publisher: "OL")

    book.assign_metadata(Extractors::Result.new(title: "From path", publisher: "path"), source: "path")
    expect(book.reload).to have_attributes(title: "From file", publisher: "OL")

    book.assign_metadata(Extractors::Result.new(title: "File again"), source: "file")
    expect(book.reload.title).to eq("File again")
    expect(book.metadata_sources).to include("title" => "file", "publisher" => "open_library")
  end

  it "never erases data from automatic sources, only the user can clear" do
    book.assign_metadata(result, source: "file")
    book.assign_metadata(Extractors::Result.new, source: "file")
    expect(book.reload).to have_attributes(title: "The Gate of Vale", publisher: "Press")
    expect(book.authors.size).to eq(2)

    book.assign_metadata(Extractors::Result.new(title: "Mine"), source: "user")
    expect(book.reload).to have_attributes(title: "Mine", publisher: nil, series: nil)
    expect(book.authors).to be_empty
    expect(book.cover).not_to be_attached
  end

  it "replaces the cover when the bytes change" do
    book.assign_metadata(result, source: "file")
    other_png = Snugread::SampleBooks.cover_image("Other", "Cover", format: ".png", width: 200, height: 300)
    expect {
      book.assign_metadata(result.with(cover: { io: StringIO.new(other_png), filename: "o.png", content_type: "image/png" }), source: "file")
    }.to change { book.reload.cover.blob.checksum }
  end

  it "keeps a history line per changed field, with the old value, the new one and the source" do
    book.assign_metadata(Extractors::Result.new(title: "Draft", authors: [ { name: "Zed Writer", role: "author" } ]), source: "path")
    book.update_columns(verified_at: Time.current)

    expect { book.assign_metadata(result.with(cover: nil, subjects: []), source: "bnf") }.to change(BookChange, :count)
    expect(book.reload.verified_at).to be_nil

    changes = book.book_changes.where(source: "bnf").index_by(&:field)
    expect(changes["title"]).to have_attributes(old_value: "Draft", new_value: "The Gate of Vale")
    expect(changes["authors"]).to have_attributes(old_value: "Zed Writer", new_value: "Zed Writer, Ann Translator")
    expect(changes["series"]).to have_attributes(old_value: nil, new_value: "Chronicles of Vale")

    expect { book.assign_metadata(result.with(cover: nil, subjects: []), source: "bnf") }.not_to change(BookChange, :count)
  end
end
