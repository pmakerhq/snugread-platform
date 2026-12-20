module Identification
  # Picks the book's own ISBN out of the text of its first and last pages, or nil when unsure.
  # Only checksum-valid ISBNs count. One printed after an "ISBN" label wins over a bare number, and one
  # near the legal notice ("Dépôt légal", copyright) wins over the others: a page listing several ISBNs
  # without a legal notice ("by the same author") is someone else's books. A bare ISBN-10 is never trusted.
  module IsbnText
    NUMBER = /(?<![\d-])(?:\d[ \-‐]?){9,12}[\dX](?![\dX])/i
    LABEL = /\b(?:ISBN|EAN)\b[^\d\n]{0,20}\z/i
    LEGAL = /d[ée]p[ôo]t\s+l[ée]gal|legal\s+deposit|copyright|©|all\s+rights\s+reserved|tous\s+droits|achev[ée]\s+d.imprimer|printed\s+in|imprim[ée]\s+en/i
    NEAR_LEGAL = 400
    CROWDED = 3
    # "Tome 12", "T.12", "vol. 3", "n°36": a series position, only ever used as a search hint.
    POSITION = /(?:\btome|\bt\.|\bvol(?:ume)?\.?|\bn[°º]|\bno\.|\bnum[ée]ro|#)\s*(\d{1,3})\b/i

    Hit = Data.define(:isbn, :labeled, :legal_distance, :digits)

    module_function

    def find(chunks)
      hits = chunks.flat_map { hits(_1.to_s) }
      labeled = hits.select(&:labeled)
      pool = labeled.any? ? labeled : hits.select { _1.digits == 13 && _1.isbn.start_with?("978", "979") }
      near = pool.select(&:legal_distance)
      return near.min_by(&:legal_distance).isbn if near.any?

      pool.map(&:isbn).uniq.one? ? pool.first.isbn : nil
    end

    def position(text) = text.to_s[POSITION, 1]&.to_i&.then { _1 if _1.positive? }

    def hits(text)
      legal = text.enum_for(:scan, LEGAL).map { Regexp.last_match.begin(0) }
      found = text.enum_for(:scan, NUMBER).filter_map do
        match = Regexp.last_match
        isbn = Extractors::Isbn.normalize(match[0].delete(" ‐")) or next
        distance = legal.map { (_1 - match.begin(0)).abs }.min
        Hit.new(isbn:, labeled: text[[ match.begin(0) - 30, 0 ].max...match.begin(0)].match?(LABEL),
                legal_distance: (distance if distance && distance <= NEAR_LEGAL), digits: match[0].delete("^0-9X").size)
      end
      # A list of other books: several ISBNs and no legal notice on the page.
      found.map(&:isbn).uniq.size >= CROWDED && legal.empty? ? [] : found
    end
  end
end
