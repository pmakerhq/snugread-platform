require "rails_helper"

RSpec.describe Books::PathInference do
  # [path, series, position, title]
  rows = [
    [ "Series 01 - Title.epub", "Series", 1, "Title" ],
    [ "Series 1.5 - Title.epub", "Series", 1.5, "Title" ],
    [ "Series 01.5 - Title.epub", "Series", 1.5, "Title" ],
    [ "SERIES 02 - TITLE.EPUB", "SERIES", 2, "TITLE" ],
    [ "Series - 03 - Title.epub", "Series", 3, "Title" ],
    [ "Series #001.cbz", "Series", 1, "Series #001" ],
    [ "Series #12 - Title.cbz", "Series", 12, "Title" ],
    [ "Series #0.cbz", "Series", 0, "Series #0" ],
    [ "Series #1.5.cbz", "Series", 1.5, "Series #1.5" ],
    [ "Series (2019) #3.cbz", "Series", 3, "Series #3" ],
    [ "Series #3 (2019).cbz", "Series", 3, "Series #3" ],
    [ "Series #3 (Digital) (c2c) [Group].cbz", "Series", 3, "Series #3" ],
    [ "Series #1984.cbz", "Series", 1984, "Series #1984" ],
    [ "Series - Vol. 2.pdf", "Series", 2, "Series - Vol. 2" ],
    [ "Series Vol 2.pdf", "Series", 2, "Series Vol 2" ],
    [ "Series v02.cbz", "Series", 2, "Series v02" ],
    [ "Series Volume 2.pdf", "Series", 2, "Series Volume 2" ],
    [ "Series Vol.2.pdf", "Series", 2, "Series Vol 2" ],
    [ "Series Vol 2 - Title.pdf", "Series", 2, "Title" ],
    [ "Series T02.cbz", "Series", 2, "Series T02" ],
    [ "Series Tome 2.cbz", "Series", 2, "Series Tome 2" ],
    [ "Series - Tome 02 - Title.cbz", "Series", 2, "Title" ],
    [ "Astérix T05 - Astérix et Cléopâtre.cbz", "Astérix", 5, "Astérix et Cléopâtre" ],
    [ "Series_01_-_Title.epub", "Series", 1, "Title" ],
    [ "Series.01.-.Title.epub", "Series", 1, "Title" ],
    [ "Series ０１ - Title.epub", "Series", 1, "Title" ],
    [ "Series 01-03.cbz", "Series", nil, "Series 01-03" ],
    [ "Series v01-v03.cbz", "Series", nil, "Series v01-v03" ],
    [ "Series #1-3.cbz", "Series", nil, "Series #1-3" ],
    [ "Fahrenheit 451.epub", nil, nil, "Fahrenheit 451" ],
    [ "1984.epub", nil, nil, "1984" ],
    [ "Title 2001.epub", nil, nil, "Title 2001" ],
    [ "2001 - A Space Odyssey.epub", nil, nil, "2001 - A Space Odyssey" ],
    [ "Les Misérables.epub", nil, nil, "Les Misérables" ],
    [ "The_Great_Book.epub", nil, nil, "The Great Book" ],
    [ "The.Great.Book.epub", nil, nil, "The Great Book" ],
    [ "Plain Title (1951).epub", nil, nil, "Plain Title" ],
    [ "Plain Title [Group].epub", nil, nil, "Plain Title" ],
    [ "Author/Series/03 - Title.epub", "Series", 3, "Title" ],
    [ "Author/Series/003.cbz", "Series", 3, "003" ],
    [ "Series/003.cbz", "Series", 3, "003" ],
    [ "Series/1984.cbz", nil, nil, "1984" ],
    [ "Series/1984 - Title.cbz", "Series", 1984, "Title" ],
    [ "03 - Title.epub", nil, nil, "03 - Title" ],
    [ "Comics/Publisher/Series/2019/05 - Title.cbz", "2019", 5, "Title" ],
    [ "Author Name/Some Book.epub", nil, nil, "Some Book" ],
    [ "Series - 03.cbz", "Series", 3, "Series - 03" ],
    [ "Title - 2001.epub", nil, nil, "Title - 2001" ],
    [ "Ariol - Les trois baudets.epub", nil, nil, "Ariol - Les trois baudets" ],
    [ "Ariol/Ariol - Les trois baudets.cbz", "Ariol", nil, "Les trois baudets" ],
    [ "Ariol - T04 - Les trois baudets.cbz", "Ariol", 4, "Les trois baudets" ],
    [ "Ariol T04 - Les trois baudets.cbz", "Ariol", 4, "Les trois baudets" ],
    [ "Ariol #4 - Les trois baudets.cbz", "Ariol", 4, "Les trois baudets" ],
    [ "Ariol 04 - Les trois baudets.cbz", "Ariol", 4, "Les trois baudets" ],
    [ "Unknown Author/Title (1999)/Title - Unknown Author.epub", nil, nil, "Title" ],
    [ "Unknown Author/Ariol - Le canard cale (2020)/Ariol - Le canard cale - Unknown Author.pdf", nil, nil, "Ariol - Le canard cale" ],
    [ "", nil, nil, nil ]
  ]

  rows.each do |path, series, position, title|
    it "infers #{path.inspect}" do
      result = described_class.call(path)
      expect(result).to have_attributes(series:, series_position: position, title:)
      expect(result).to have_attributes(authors: [], language: nil, cover: nil, isbn: nil)
    end
  end

  it "reads the author from the organizer's standalone layout" do
    expect(described_class.call("Author Name/Title (1999)/Title - Author Name.epub"))
      .to have_attributes(title: "Title", series: nil, authors: [ { name: "Author Name", sort_name: nil, role: "author" } ])
    expect(described_class.call("Author Name/Title 2 (1999)/Title 2 - Author Name.epub")).to have_attributes(title: "Title 2")
  end

  describe "comics and known names" do
    def names(result) = result.authors.pluck(:name)

    # [path, series, position, title, authors]
    [
      [ "Ariol - Les trois baudets.cbz", "Ariol", nil, "Les trois baudets", [] ],
      [ "Ariol - Un petit âne comme vous et moi.cbr", "Ariol", nil, "Un petit âne comme vous et moi", [] ],
      [ "Ariol - Une jolie vache.cbz", "Ariol", nil, "Une jolie vache", [] ],
      [ "Unknown Author/Ariol - Les trois baudets/Ariol - Les trois baudets - Unknown Author.cbz", "Ariol", nil, "Les trois baudets", [] ],
      [ "Unknown Author/Ariol - Le canard cale (2020)/Ariol - Le canard cale - Unknown Author.pdf", "Ariol", nil, "Le canard cale", [] ],
      [ "Tiny Heroes - The Big Day.cbz", "Tiny Heroes", nil, "The Big Day", [] ],
      [ "2001 - A Space Odyssey.cbz", nil, nil, "2001 - A Space Odyssey", [] ]
    ].each do |path, series, position, title, authors|
      it "reads #{path.inspect} as a comic" do
        result = described_class.call(path, comic: true)
        expect(result).to have_attributes(series:, series_position: position, title:)
        expect(names(result)).to eq(authors)
      end
    end

    it "resolves an ambiguous \"A - B\" to the series or author the library knows" do
      series = ->(name) { name == "Les Misérables" }
      authors = ->(name) { %w[ Zola Hugo ].include?(name) }

      expect(described_class.call("Les Misérables - Fantine.epub", known_series: series)).to have_attributes(series: "Les Misérables", title: "Fantine")
      found = described_class.call("Zola - Germinal.epub", known_author: authors)
      expect([ found.series, found.title, names(found) ]).to eq([ nil, "Germinal", [ "Zola" ] ])
      found = described_class.call("Notre-Dame de Paris - Hugo.epub", known_author: authors)
      expect([ found.series, found.title, names(found) ]).to eq([ nil, "Notre-Dame de Paris", [ "Hugo" ] ])
      found = described_class.call("Hugo - Les Contemplations.cbz", comic: true, known_author: authors)
      expect([ found.series, found.title, names(found) ]).to eq([ nil, "Les Contemplations", [ "Hugo" ] ])
    end

    it "takes the top folder as author only when the library knows it" do
      known = ->(name) { name == "Emmanuel Guibert" }

      found = described_class.call("Emmanuel Guibert/Ariol/03 - Les trois baudets.cbz", known_author: known)
      expect([ found.series, found.series_position, found.title, names(found) ]).to eq([ "Ariol", 3, "Les trois baudets", [ "Emmanuel Guibert" ] ])
      expect(names(described_class.call("Comics/Ariol/03 - Les trois baudets.cbz", known_author: known))).to eq([])
    end
  end

  it "round-trips BookLayout.relative_path" do
    {
      { format: "epub", title: "The Gate", author: "Bastien Roy", series: "Chronicles of Vale", series_position: 2 } => [ "Chronicles of Vale", 2, "The Gate" ],
      { format: "cbz", title: "Issue", series: "Tiny Heroes", series_position: 7 } => [ "Tiny Heroes", 7, "Issue" ],
      { format: "cbz", title: "Tiny Heroes #7", series: "Tiny Heroes", series_position: 7 } => [ "Tiny Heroes", 7, "Tiny Heroes #007" ],
      { format: "epub", title: "Solo Book", author: "Ann Writer", year: 1999 } => [ nil, nil, "Solo Book" ],
      { format: "cbz", title: "Les trois baudets", series: "Ariol" } => [ "Ariol", nil, "Les trois baudets" ],
      { format: "pdf", title: "Le canard calé", year: 2020 } => [ nil, nil, "Le canard calé" ]
    }.each do |args, (series, position, title)|
      path = BookLayout.relative_path(**args)
      expect(described_class.call(path)).to have_attributes(series:, series_position: position, title:), path
    end
  end
end
