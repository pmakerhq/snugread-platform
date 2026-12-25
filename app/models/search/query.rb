module Search
  # Turns raw user input into a safe FTS5 MATCH expression. Every term is double-quoted so FTS5
  # operators (AND, OR, NOT, NEAR, *, -, parentheses...) in the input are never interpreted:
  # a balanced "..." is a phrase, the last bare term matches by prefix, 1-character terms are dropped
  # unless the whole query is that one character.
  class Query
    WORD = /[\p{L}\p{N}]/

    def initialize(raw)
      @raw = raw.to_s.unicode_normalize(:nfc).scrub.delete("\u0000")
    end

    # nil when nothing searchable is left.
    def to_fts = (expressions.join(" ") if expressions.any?)

    # Some of the terms, and all of them within a few lines: to find the places of a text that has them all.
    def any = expressions.join(" OR ")
    def near = "NEAR(#{expressions.join(" ")}, 30)"

    def blank? = to_fts.nil?

    private

    def expressions
      @expressions ||= begin
        items = parts
        items.reject! { |kind, text| kind == :term && text.length < 2 } if items.size > 1
        quoted = items.map { |_, text| %("#{text.gsub('"', '""')}") }
        quoted[-1] += "*" if items.any? && items.last.first == :term
        quoted
      end
    end

    # [[:phrase, text] | [:term, text]] in input order. A lone quote is a separator, never part of a term.
    def parts
      @raw.scan(/"([^"]*)"|([^\s"]+)/).filter_map do |phrase, term|
        text = (phrase || term).squish
        next unless text.match?(WORD)

        [ phrase ? :phrase : :term, text ]
      end
    end
  end
end
