require "rails_helper"

RSpec.describe BookLayout do
  describe ".relative_path" do
    {
      "series" => [ { format: "epub", title: "The Fellowship", author: "J. R. R. Tolkien", series: "Middle-earth", series_position: 1 },
                    "J. R. R. Tolkien/Middle-earth/Middle-earth 01 - The Fellowship.epub" ],
      "decimal position" => [ { format: "EPUB", title: "Novella", author: "A", series: "S", series_position: BigDecimal("1.5") },
                              "A/S/S 01.5 - Novella.epub" ],
      "series without position" => [ { format: "epub", title: "T", author: "A", series: "S" }, "A/S/S - T.epub" ],
      "standalone" => [ { format: "epub", title: "Emma", author: "Jane Austen", year: 1815 }, "Jane Austen/Emma (1815)/Emma - Jane Austen.epub" ],
      "standalone without year" => [ { format: "pdf", title: "Emma", author: "Jane Austen" }, "Jane Austen/Emma/Emma - Jane Austen.pdf" ],
      "unknown author" => [ { format: "epub", title: "Emma" }, "Unknown Author/Emma/Emma - Unknown Author.epub" ],
      "comic in a series" => [ { format: "cbz", title: "Pilot", author: "A", series: "Saga", series_position: 7 }, "Saga/Saga #007 - Pilot.cbz" ],
      "comic titled only by its number" => [ { format: "cbz", title: "Saga #007", series: "Saga", series_position: 7 }, "Saga/Saga #007.cbz" ],
      "comic decimal" => [ { format: "cbr", title: "Pilot", series: "Saga", series_position: BigDecimal("7.5") }, "Saga/Saga #007.5 - Pilot.cbr" ],
      "comic without series" => [ { format: "cbz", title: "Maus", author: "Art Spiegelman" }, "Art Spiegelman/Maus/Maus - Art Spiegelman.cbz" ],
      "forbidden characters" => [ { format: "epub", title: "Who? What: Why", author: "A/B" }, "A_B/Who_ What - Why/Who_ What - Why - A_B.epub" ]
    }.each do |name, (args, expected)|
      it "builds the #{name} path" do
        expect(described_class.relative_path(**args)).to eq(expected)
        expect(described_class.relative_path(**args)).to eq(expected)
      end
    end
  end

  describe ".sanitize" do
    it "replaces forbidden characters and control characters" do
      expect(described_class.sanitize("a/b\\c*d?e\"f<g>h|i\tj")).to eq("a_b_c_d_e_f_g_h_i_j")
      expect(described_class.sanitize("Title: Sub")).to eq("Title - Sub")
    end

    it "strips leading dots and trailing dots and spaces" do
      expect(described_class.sanitize("..hidden. . ")).to eq("hidden")
      expect(described_class.sanitize("..")).to eq("Unknown")
    end

    it "suffixes Windows reserved names" do
      expect(described_class.sanitize("con")).to eq("con_")
      expect(described_class.sanitize("LPT3.epub")).to eq("LPT3_.epub")
      expect(described_class.sanitize("Console")).to eq("Console")
    end

    it "normalizes to NFC" do
      expect(described_class.sanitize("Cafe\u0301")).to eq("Caf\u00E9")
    end

    it "truncates to 200 bytes on a character boundary and keeps the extension" do
      result = described_class.sanitize("é" * 150 + ".epub")
      expect(result.bytesize).to be <= 200
      expect(result).to end_with(".epub")
      expect(result).to be_valid_encoding
    end

    it "never returns an empty name" do
      expect(described_class.sanitize("")).to eq("Unknown")
      expect(described_class.sanitize("...")).to eq("Unknown")
      expect(described_class.sanitize("???")).to eq("___")
      expect(described_class.sanitize("😀")).to eq("😀")
    end
  end
end
