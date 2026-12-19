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
    [ "Author Name/Title (1999)/Title - Author Name.epub", nil, nil, "Title" ],
    [ "Author Name/Title 2 (1999)/Title 2 - Author Name.epub", nil, nil, "Title 2" ],
    [ "", nil, nil, nil ]
  ]

  rows.each do |path, series, position, title|
    it "infers #{path.inspect}" do
      result = described_class.call(path)
      expect(result).to have_attributes(series:, series_position: position, title:)
      expect(result).to have_attributes(authors: [], language: nil, cover: nil, isbn: nil)
    end
  end

  it "round-trips BookLayout.relative_path" do
    {
      { format: "epub", title: "The Gate", author: "Bastien Roy", series: "Chronicles of Vale", series_position: 2 } => [ "Chronicles of Vale", 2, "The Gate" ],
      { format: "cbz", title: "Issue", series: "Tiny Heroes", series_position: 7 } => [ "Tiny Heroes", 7, "Tiny Heroes #007" ],
      { format: "epub", title: "Solo Book", author: "Ann Writer", year: 1999 } => [ nil, nil, "Solo Book" ]
    }.each do |args, (series, position, title)|
      path = BookLayout.relative_path(**args)
      expect(described_class.call(path)).to have_attributes(series:, series_position: position, title:), path
    end
  end
end
