require "rails_helper"

RSpec.describe KeptBooks, :library_roots do
  let(:user) { create(:user) }
  let(:library) { create(:library) }

  def add(name, **attributes)
    path = Pathname(library.path).join("#{name}.epub")
    path.write(name)
    create(:book, library:, relative_path: "#{name}.epub", format: "epub", status: "ready", title: name, **attributes)
  end

  def copy_of(book) = described_class.new(user, [ book.id ]).copies.first

  it "leaves out the books this server cannot open any more" do
    kept, trashed, missing, gone = %w[ kept trashed missing gone ].map { add(_1) }
    trashed.update!(removed_at: Time.current)
    missing.update!(status: "missing")
    File.delete(Pathname(library.path).join("gone.epub"))

    expect(described_class.new(user, [ kept, trashed, missing, gone ].map(&:id)).copies.map(&:id)).to eq([ kept.id ])
  end

  it "changes the version with the file only" do
    book = add("emma")
    version = copy_of(book).version
    book.update!(title: "Emma, again")
    expect(copy_of(book).version).to eq(version)

    Pathname(library.path).join("emma.epub").write("longer than before")
    expect(copy_of(book).version).not_to eq(version)
  end

  it "changes the stamp with what the reader page shows: metadata, notes, settings, language" do
    book = add("emma")
    stamps = [ -> { }, -> { book.update!(title: "Emma, again") }, -> { create(:bookmark, user:, book:) }, -> { create(:annotation, user:, book:) },
               -> { user.annotations.destroy_all }, -> { user.update!(theme: "dark") } ].map { |change| change.call; copy_of(book).stamp }
    stamps << I18n.with_locale(:fr) { copy_of(book).stamp }

    expect(stamps.each_cons(2)).to all(satisfy { |before, after| before != after })
    expect(copy_of(book).stamp).to eq(stamps[-2])
  end

  it "changes the stamp of a comic with its layout, or the one of its series" do
    series = Series.create!(name: "Saga")
    book, other = add("saga1", series:), add("alone")
    ComicSetting.save_for!(user:, book:, layout: "double")
    stamps = [ copy_of(book).stamp, copy_of(other).stamp ]
    travel_to(1.minute.from_now) { ComicSetting.save_for!(user:, book:, layout: "scroll") }

    expect(copy_of(book).stamp).not_to eq(stamps.first)
    expect(copy_of(other).stamp).to eq(stamps.last)
  end

  it "does not change the stamp for another reader's notes" do
    book = add("emma")
    expect { create(:bookmark, book:) }.not_to change { copy_of(book).stamp }
  end

  it "names the next volume the user has not read" do
    series = Series.create!(name: "Saga")
    first, second, third = (1..3).map { add("saga#{_1}", series:, series_position: _1) }
    expect(copy_of(first).next_volume).to eq(second)

    ReadStatus.set(user:, book: second, status: :read)
    expect(copy_of(first).next_volume).to eq(third)
    expect(copy_of(third).next_volume).to be_nil
    expect(copy_of(add("alone")).next_volume).to be_nil
  end
end
