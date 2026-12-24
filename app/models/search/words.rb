module Search
  # Books whose title, authors, series, description or subjects have some of the words of a query: the rarer the word in
  # the library, the more it counts. The text of the books is left out: it holds most words, and would show pages nobody
  # has read yet.
  class Words
    COLUMNS = "{#{BookSearchEntry::METADATA.join(" ")}}".freeze
    MAXIMUM = 12
    SHORTEST = 3
    # A word that this share of the library has says nothing, in any language.
    COMMON = 0.2
    FEW = 5
    # Answers with less than this share of the best score only have the dullest of the words.
    ENOUGH = 0.5

    def initialize(query)
      @words = query.downcase.scan(/[\p{L}\p{N}]+/).uniq.reject { it.length < SHORTEST }.first(MAXIMUM)
    end

    def matches
      ids = best
      books = Book.browsable.with_card_data.where(id: ids).index_by(&:id)
      snippets = BookSearchEntry.snippets(ids, expression(@telling))
      ids.filter_map { |id| Closest::Match.new(book: books[id], kind: "words", text: snippets[id]) if books[id] }
    end

    private

    # Not bm25: it weighs the length of the whole row, and a long book is no worse an answer.
    def best
      total = BookSearchEntry.count
      scores = Hash.new(0.0)
      @telling = @words.select do |word|
        ids = BookSearchEntry.where("book_search_entries MATCH ?", expression([ word ])).pluck(:rowid)
        next if ids.empty? || ids.size > [ total * COMMON, FEW ].max

        ids.each { scores[it] += Math.log(1 + total.fdiv(ids.size)) }
      end
      return [] if scores.empty?

      least = scores.values.max * ENOUGH
      # Removed books keep their row until the index catches up: some more than needed.
      scores.select { |_, score| score >= least }.sort_by { |id, score| [ -score, id ] }.first(Closest::SIZE * 2).map(&:first)
    end

    def expression(words) = "#{COLUMNS} : (#{words.map { %("#{it}"*) }.join(" OR ")})"
  end
end
