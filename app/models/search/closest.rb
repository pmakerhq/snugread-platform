module Search
  # The books closest to what a reader describes, for a book they half remember: by meaning when the admin has set it up,
  # by the words they used otherwise, or while Ollama does not answer. Each comes with the text that matched.
  #
  # Only text this reader may see counts, so a book found by a page they have not read never comes up: not even the
  # order of the answers tells anything (docs/v2.md, "No spoilers").
  class Closest
    SIZE = 10
    # From this many words, a query describes a book more than it names one.
    DESCRIPTION = 4

    # kind: about (what the book is about), opening, passage (one the reader has read) or words. text: an excerpt of what
    # matched, nil when it is the title and the author; the words found are between the sentinels of
    # BookSearchEntry. section: title of the chapter of a passage, when it has one.
    Match = Data.define(:book, :kind, :text, :section) do
      def initialize(book:, kind:, text: nil, section: nil) = super
    end

    def self.description?(query) = query.exclude?('"') && query.split.size >= DESCRIPTION

    attr_reader :query, :user

    def initialize(query, user:)
      @query = query
      @user = user
    end

    # :meaning or :words, how the matches were found.
    def by = matches && @by

    def matches = @matches ||= find

    private

    def find
      if Setting.search_by_meaning?
        found = Meaning.new(query, user:).matches
        @by = :meaning
        return found if found.any?
      end
      by_words
    rescue Enrichment::Error => e
      Rails.logger.warn("Search by meaning: #{e.class.name.demodulize} #{e.message}")
      by_words
    end

    def by_words
      @by = :words
      Words.new(query).matches
    end
  end
end
